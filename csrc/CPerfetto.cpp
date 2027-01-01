#include "CPerfetto.h"

#include "perfetto_c.h"

#include <mutex>
#include <vector>

namespace {

constexpr uint32_t flush_timeout_ms = 5000;

// Without a recording its flag is false, so adding a slice does nothing.
PerfettoTeCategory slices = {&perfetto_atomic_false, nullptr, {"slices", "", nullptr, 0}, 0};
std::mutex mutex;
bool is_recording = false;

void initialize() {
    PerfettoProducerInitArgs args = PERFETTO_PRODUCER_INIT_ARGS_INIT();
    args.backends = PERFETTO_BACKEND_IN_PROCESS;
    PerfettoProducerInit(args);
    PerfettoTeInit();
    PerfettoTeCategoryRegister(&slices);
    PerfettoTePublishCategories();
}

/// The setup of a recording as the protobuf message that Perfetto expects.
std::vector<uint8_t> configuration(uint32_t ring_buffer_kb, uint32_t repeat_names_ms) {
    PerfettoPbMsgWriter writer;
    PerfettoHeapBuffer *heap = PerfettoHeapBufferCreate(&writer);
    perfetto_protos_TraceConfig config;
    PerfettoPbMsgInit(&config.msg, &writer);

    perfetto_protos_TraceConfig_BufferConfig buffer;
    perfetto_protos_TraceConfig_begin_buffers(&config, &buffer);
    perfetto_protos_TraceConfig_BufferConfig_set_size_kb(&buffer, ring_buffer_kb);
    perfetto_protos_TraceConfig_BufferConfig_set_fill_policy(&buffer, perfetto_protos_TraceConfig_BufferConfig_RING_BUFFER);
    perfetto_protos_TraceConfig_end_buffers(&config, &buffer);

    perfetto_protos_TraceConfig_DataSource source;
    perfetto_protos_TraceConfig_begin_data_sources(&config, &source);
    perfetto_protos_DataSourceConfig source_config;
    perfetto_protos_TraceConfig_DataSource_begin_config(&source, &source_config);
    perfetto_protos_DataSourceConfig_set_cstr_name(&source_config, "track_event");
    // Without a pattern no category records anything, and Perfetto does not report it.
    perfetto_protos_TrackEventConfig events;
    perfetto_protos_DataSourceConfig_begin_track_event_config(&source_config, &events);
    perfetto_protos_TrackEventConfig_set_cstr_enabled_categories(&events, "*");
    perfetto_protos_DataSourceConfig_end_track_event_config(&source_config, &events);
    perfetto_protos_TraceConfig_DataSource_end_config(&source, &source_config);
    perfetto_protos_TraceConfig_end_data_sources(&config, &source);

    if (repeat_names_ms > 0) {
        perfetto_protos_TraceConfig_IncrementalStateConfig state;
        perfetto_protos_TraceConfig_begin_incremental_state_config(&config, &state);
        perfetto_protos_TraceConfig_IncrementalStateConfig_set_clear_period_ms(&state, repeat_names_ms);
        perfetto_protos_TraceConfig_end_incremental_state_config(&config, &state);
    }

    std::vector<uint8_t> bytes(PerfettoPbMsgWriterGetWrittenSize(&writer));
    PerfettoHeapBufferCopyInto(heap, &writer, bytes.data(), bytes.size());
    PerfettoHeapBufferDestroy(heap, &writer);
    return bytes;
}

PerfettoTracingSessionImpl *session(CPerfettoRecording *recording) {
    return reinterpret_cast<PerfettoTracingSessionImpl *>(recording);
}

} // namespace

CPerfettoRecording *cperfetto_start(uint32_t ring_buffer_kb, uint32_t repeat_names_ms) {
    std::lock_guard<std::mutex> lock(mutex);
    if (is_recording) return nullptr;
    static std::once_flag once;
    std::call_once(once, initialize);

    PerfettoTracingSessionImpl *session = PerfettoTracingSessionCreate(PERFETTO_BACKEND_IN_PROCESS);
    if (!session) return nullptr;
    std::vector<uint8_t> config = configuration(ring_buffer_kb, repeat_names_ms);
    PerfettoTracingSessionSetup(session, config.data(), config.size());
    PerfettoTracingSessionStartBlocking(session);
    // Neither call above reports a failure. A recording that runs has switched the category on.
    if (!PERFETTO_ATOMIC_LOAD(slices.enabled)) {
        PerfettoTracingSessionDestroy(session);
        return nullptr;
    }
    is_recording = true;
    return reinterpret_cast<CPerfettoRecording *>(session);
}

void cperfetto_stop(CPerfettoRecording *recording) {
    if (!recording) return;
    std::lock_guard<std::mutex> lock(mutex);
    PerfettoTracingSessionStopBlocking(session(recording));
    PerfettoTracingSessionDestroy(session(recording));
    is_recording = false;
}

uint64_t cperfetto_now(void) {
    return PerfettoTeGetTimestamp().value;
}

void cperfetto_begin(const char *name) {
    PERFETTO_TE(slices, PERFETTO_TE_SLICE_BEGIN(name));
}

void cperfetto_end(void) {
    PERFETTO_TE(slices, PERFETTO_TE_SLICE_END());
}

void cperfetto_slice(const char *track, uint64_t row, const char *name, uint64_t begin, uint64_t end) {
    PerfettoTeTimestamp time = PerfettoTeGetTimestamp(); // for the number of the clock
    time.value = begin;
    PERFETTO_TE(slices, PERFETTO_TE_SLICE_BEGIN(name), PERFETTO_TE_TIMESTAMP(time),
                PERFETTO_TE_NAMED_TRACK(track, row, PerfettoTeProcessTrackUuid()));
    time.value = end;
    PERFETTO_TE(slices, PERFETTO_TE_SLICE_END(), PERFETTO_TE_TIMESTAMP(time),
                PERFETTO_TE_NAMED_TRACK(track, row, PerfettoTeProcessTrackUuid()));
}

void cperfetto_flush_thread(const char *name) {
    PERFETTO_TE(slices, PERFETTO_TE_INSTANT(name), PERFETTO_TE_FLUSH());
}

bool cperfetto_read(CPerfettoRecording *recording, CPerfettoReadCallback callback, void *context) {
    struct Reader {
        CPerfettoReadCallback callback;
        void *context;
    } reader = {callback, context};
    bool is_complete = PerfettoTracingSessionFlushBlocking(session(recording), flush_timeout_ms);
    PerfettoTracingSessionReadTraceBlocking(
        session(recording),
        [](PerfettoTracingSessionImpl *, const void *bytes, size_t count, bool, void *argument) {
            auto *reader = static_cast<Reader *>(argument);
            if (count > 0) reader->callback(bytes, count, reader->context);
        },
        &reader);
    return is_complete;
}
