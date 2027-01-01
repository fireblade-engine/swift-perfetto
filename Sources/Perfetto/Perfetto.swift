#if canImport(CPerfetto)
@_exported import CPerfetto
#else
#error("Perfetto is not supported on this platform")
#endif
