# Diagnostics fixtures

Two crash reports in the JSON MetricKit hands the app (`MXDiagnosticPayload.jsonRepresentation()`), made from the crash reports macOS wrote when TestFlight build 0.3.0 (7) ran as the iPad app on a Mac.
Each crashed thread is one chain of frames nested through `subFrames`, as MetricKit nests them, with the frame that crashed first.
The other threads are kept as they were.

- `sheet-crash-158-frames.json`: the app stopped when a sheet opened without the data it reads, 158 frames deep on the main thread.
- `report-crash-747-frames.json`: the next launch, when the app crashed again turning that report into its own: a stack overflow 747 frames deep on MetricKit's queue, inside Foundation's JSON writer.
  The macOS crash report lists the first 21 and last 24 frames and leaves out the recursion between them.
  It is put back here by repeating the report's six-frame recursion cycle until the frame count and the recursion depth match what the report states (747 frames, 123 recursions).

Frames keep each binary's name, UUID, offset and address.
`regionFormat` is `JP`, the value in Xcode's sample MetricKit payload, so the tests can see it removed.
Nothing else names a person or a computer.
