/// 仅内存中的运行时标志，不持久化。
/// 诊断页、设备档案页打开时暂停 10 秒自动退出，避免用户还没看完就被 exit(0)。
class AppRuntime {
  static bool diagnosticsActive = false;
  static bool archiveActive = false;

  static bool get detailActive => diagnosticsActive || archiveActive;
}
