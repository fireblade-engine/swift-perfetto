// A small C interface to Perfetto's C SDK: record slices of one process into a ring buffer in memory and take them out
// as a trace file whenever it is wanted. Perfetto's own header is built on macros and atomics, which Swift cannot import.
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// A running recording.
typedef struct CPerfettoRecording CPerfettoRecording;

/// Receives a part of the trace; the bytes are valid only during the call.
typedef void (*CPerfettoReadCallback)(const void *bytes, size_t count, void *context);

/// Starts to record into a ring buffer that overwrites its oldest content when it is full.
///
/// A name is written once and referred to by number afterwards, so slices cannot be read once the place with their name is
/// overwritten. `repeat_names_ms` sets how often all names are written again. Up to that much is lost at the old end of a
/// trace, so choose about a tenth of the time that the ring buffer holds. With 0 a full ring buffer can hold nothing readable.
///
/// Returns NULL if Perfetto does not record, for example because of the size, or if a recording is running already.
/// Perfetto writes its reason to the standard error output.
CPerfettoRecording *cperfetto_start(uint32_t ring_buffer_kb, uint32_t repeat_names_ms);

/// Stops the recording and discards what it holds. Not while another thread reads it.
void cperfetto_stop(CPerfettoRecording *recording);

/// The current time in nanoseconds on the clock that slices use.
uint64_t cperfetto_now(void);

/// Begins a slice on the calling thread, inside the slices that are open there. Does nothing while nothing records.
void cperfetto_begin(const char *name);

/// Ends the slice that began last on the calling thread.
void cperfetto_end(void);

/// Adds a slice with a given time to a track of its own, for work that does not run on a thread of this process.
///
/// Tracks with the same name are shown as one. Slices that may overlap need different values of `row`.
void cperfetto_slice(const char *track, uint64_t row, const char *name, uint64_t begin, uint64_t end);

/// Adds a mark with this name and hands over everything that the calling thread has recorded.
///
/// Call it on each thread whose latest slices have to be in the next `cperfetto_read`.
void cperfetto_flush_thread(const char *name);

/// Takes everything out of the ring buffer and passes it to `callback` in several parts. The calls come from a thread of Perfetto while this one waits.
///
/// Together the parts are a trace file. The traces of several calls, one after another in one file, are one trace too.
/// Slices that are open now have no end in this trace. Other threads may go on recording; one thread reads at a time.
///
/// Returns false if Perfetto did not confirm within five seconds that everything was handed over.
bool cperfetto_read(CPerfettoRecording *recording, CPerfettoReadCallback callback, void *context);

#ifdef __cplusplus
}
#endif
