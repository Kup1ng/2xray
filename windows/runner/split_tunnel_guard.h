#ifndef RUNNER_SPLIT_TUNNEL_GUARD_H_
#define RUNNER_SPLIT_TUNNEL_GUARD_H_

#include <optional>

// Runs the Core for a split tunnel when the process was started as
//   2xray.exe "--split-tunnel" "<adapter>" "<tunnel DNS>" <Core arguments>
// and returns its exit code. Returns nothing for an ordinary App start.
//
// While the Core runs, its adapter stays behind the physical one, so programs
// that look for the main adapter keep finding the real one, and Windows asks
// the tunnel DNS first. Both end with the Core; neither survives a reboot.
std::optional<int> RunSplitTunnelGuard(const wchar_t* command_line);

#endif  // RUNNER_SPLIT_TUNNEL_GUARD_H_
