#include "split_tunnel_guard.h"

#include <winsock2.h>
#include <ws2ipdef.h>
#include <windows.h>
#include <iphlpapi.h>
#include <netioapi.h>
#include <shellapi.h>

#include <cwchar>
#include <string>

namespace {

constexpr wchar_t kOption[] = L"--split-tunnel";
constexpr wchar_t kCoreName[] = L"2xrayCore.exe";
constexpr ULONG kAdapterMetric = 500;
constexpr DWORD kCheckMilliseconds = 500;
constexpr wchar_t kPolicyKey[] =
    L"SYSTEM\\CurrentControlSet\\Services\\Dnscache\\Parameters\\"
    L"DnsPolicyConfig";
constexpr wchar_t kRuleKey[] =
    L"SYSTEM\\CurrentControlSet\\Services\\Dnscache\\Parameters\\"
    L"DnsPolicyConfig\\{5C0B7F0E-2A41-4E0B-9D57-2B1C6E2F8A90}";

void NotifyDnsClient() {
  // Best effort: the DNS Client service rereads its rules and drops answers
  // that came from the previous servers.
  if (SC_HANDLE manager = OpenSCManagerW(nullptr, nullptr, SC_MANAGER_CONNECT)) {
    if (SC_HANDLE service =
            OpenServiceW(manager, L"Dnscache", SERVICE_PAUSE_CONTINUE)) {
      SERVICE_STATUS status = {};
      ControlService(service, SERVICE_CONTROL_PARAMCHANGE, &status);
      CloseServiceHandle(service);
    }
    CloseServiceHandle(manager);
  }
  if (HMODULE dnsapi = LoadLibraryExW(L"dnsapi.dll", nullptr,
                                      LOAD_LIBRARY_SEARCH_SYSTEM32)) {
    using Flush = BOOL(WINAPI*)();
    if (auto flush = reinterpret_cast<Flush>(
            GetProcAddress(dnsapi, "DnsFlushResolverCache"))) {
      flush();
    }
    FreeLibrary(dnsapi);
  }
}

void RemoveDnsRule() {
  if (RegDeleteKeyExW(HKEY_LOCAL_MACHINE, kRuleKey, KEY_WOW64_64KEY, 0) ==
      ERROR_SUCCESS) {
    NotifyDnsClient();
  }
}

bool SetText(HKEY key, const wchar_t* name, DWORD type,
             const std::wstring& value) {
  return RegSetValueExW(
             key, name, 0, type,
             reinterpret_cast<const BYTE*>(value.c_str()),
             static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}

bool SetNumber(HKEY key, const wchar_t* name, DWORD value) {
  return RegSetValueExW(key, name, 0, REG_DWORD,
                        reinterpret_cast<const BYTE*>(&value),
                        sizeof(value)) == ERROR_SUCCESS;
}

// A name resolution policy for every name. The key is volatile, so a crash or
// a power cut cannot leave the computer without DNS after a restart.
void EnsureDnsRule(const std::wstring& server) {
  HKEY parent = nullptr;
  if (RegCreateKeyExW(HKEY_LOCAL_MACHINE, kPolicyKey, 0, nullptr, 0,
                      KEY_READ | KEY_WOW64_64KEY, nullptr, &parent,
                      nullptr) != ERROR_SUCCESS) {
    return;
  }
  RegCloseKey(parent);
  HKEY key = nullptr;
  DWORD disposition = 0;
  if (RegCreateKeyExW(HKEY_LOCAL_MACHINE, kRuleKey, 0, nullptr,
                      REG_OPTION_VOLATILE, KEY_SET_VALUE | KEY_WOW64_64KEY,
                      nullptr, &key, &disposition) != ERROR_SUCCESS) {
    return;
  }
  if (disposition != REG_CREATED_NEW_KEY) {
    RegCloseKey(key);
    return;
  }
  // REG_MULTI_SZ needs a second terminator, which the explicit null adds.
  const bool written =
      SetText(key, L"Name", REG_MULTI_SZ, std::wstring(L".\0", 2)) &&
      SetText(key, L"GenericDNSServers", REG_SZ, server) &&
      SetText(key, L"Comment", REG_SZ, L"2xray split tunnel") &&
      SetNumber(key, L"ConfigOptions", 8) && SetNumber(key, L"Version", 2);
  RegCloseKey(key);
  if (written) {
    NotifyDnsClient();
  } else {
    RemoveDnsRule();
  }
}

// The Core gives its adapter the highest priority; put it behind the others.
bool EnsureAdapterMetric(const wchar_t* adapter) {
  NET_LUID luid = {};
  if (ConvertInterfaceAliasToLuid(adapter, &luid) != NO_ERROR) return false;
  bool ready = false;
  for (const ADDRESS_FAMILY family : {static_cast<ADDRESS_FAMILY>(AF_INET),
                                      static_cast<ADDRESS_FAMILY>(AF_INET6)}) {
    MIB_IPINTERFACE_ROW row;
    InitializeIpInterfaceEntry(&row);
    row.Family = family;
    row.InterfaceLuid = luid;
    if (GetIpInterfaceEntry(&row) != NO_ERROR) continue;
    bool behind = !row.UseAutomaticMetric && row.Metric == kAdapterMetric;
    if (!behind) {
      row.UseAutomaticMetric = FALSE;
      row.Metric = kAdapterMetric;
      // Windows rejects the value it reports here for IPv4.
      if (family == AF_INET) row.SitePrefixLength = 0;
      behind = SetIpInterfaceEntry(&row) == NO_ERROR;
    }
    if (family == AF_INET) ready = behind;
  }
  return ready;
}

std::wstring CorePath() {
  std::wstring path(32768, L'\0');
  const DWORD length =
      GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size()));
  path.resize(length);
  return path.substr(0, path.find_last_of(L'\\') + 1) + kCoreName;
}

// The App quotes every argument, and the guard's own contain no quotes.
const wchar_t* SkipQuoted(const wchar_t* text, int count) {
  for (int i = 0; i < count; i++) {
    text = wcschr(text, L'"');
    if (text) text = wcschr(text + 1, L'"');
    if (!text) return nullptr;
    text++;
  }
  return text;
}

int RunCore(const std::wstring& adapter, const std::wstring& server,
            const wchar_t* core_arguments) {
  const std::wstring core = CorePath();
  std::wstring command = L"\"" + core + L"\"" + core_arguments;
  const std::wstring directory = core.substr(0, core.find_last_of(L'\\'));

  RemoveDnsRule();
  STARTUPINFOW startup = {};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process = {};
  if (!CreateProcessW(core.c_str(), command.data(), nullptr, nullptr, FALSE,
                      CREATE_NO_WINDOW | CREATE_SUSPENDED, nullptr,
                      directory.c_str(), &startup, &process)) {
    return static_cast<int>(GetLastError());
  }
  // The Core must not outlive the guard that cleans up after it.
  HANDLE job = CreateJobObjectW(nullptr, nullptr);
  if (job) {
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits,
                            sizeof(limits));
    AssignProcessToJobObject(job, process.hProcess);
  }
  ResumeThread(process.hThread);
  CloseHandle(process.hThread);

  // Repeated, as the Core sets its own metric while it starts.
  while (WaitForSingleObject(process.hProcess, kCheckMilliseconds) ==
         WAIT_TIMEOUT) {
    if (EnsureAdapterMetric(adapter.c_str())) EnsureDnsRule(server);
  }
  RemoveDnsRule();
  DWORD exit_code = 0;
  GetExitCodeProcess(process.hProcess, &exit_code);
  CloseHandle(process.hProcess);
  if (job) CloseHandle(job);
  return static_cast<int>(exit_code);
}

}  // namespace

std::optional<int> RunSplitTunnelGuard(const wchar_t* command_line) {
  int count = 0;
  wchar_t** arguments = CommandLineToArgvW(GetCommandLineW(), &count);
  if (!arguments) return std::nullopt;
  const bool requested = count > 1 && wcscmp(arguments[1], kOption) == 0;
  std::wstring adapter;
  std::wstring server;
  if (requested && count > 4) {
    adapter = arguments[2];
    server = arguments[3];
  }
  LocalFree(arguments);
  if (!requested) return std::nullopt;
  const wchar_t* core_arguments = SkipQuoted(command_line, 3);
  if (adapter.empty() || server.empty() || !core_arguments) {
    return ERROR_INVALID_PARAMETER;
  }
  return RunCore(adapter, server, core_arguments);
}
