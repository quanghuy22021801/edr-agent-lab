# 02. Windows cho người kiểm thử agent endpoint

## 1. Service

| Lệnh | Dùng để |
|---|---|
| `Get-Service WazuhSvc`, `sc.exe query WazuhSvc` | Trạng thái |
| `sc.exe qc WazuhSvc` | Cấu hình: kiểu khởi động, tài khoản chạy, đường dẫn binary |
| `sc.exe qfailure WazuhSvc` | Recovery: service bị chết thì có tự khởi động lại không (SP-03) |
| `sc.exe config WazuhSvc start= disabled` | Đổi kiểu khởi động (dấu cách sau `=` là bắt buộc) |
| `sc.exe sdshow WazuhSvc` | Ai có quyền dừng/sửa service; agent tốt sẽ siết quyền này |

Service chạy bằng **LocalSystem** có quyền cao hơn cả Administrator. Admin cục bộ có thể làm gần như mọi thứ, nên EDR thương mại phải dùng thêm cơ chế ở kernel để tự bảo vệ (xem note 04).

## 2. Registry

- Hive: `HKLM` (toàn máy), `HKCU` (user hiện tại), `HKU` (mọi user, theo SID), `HKCR`, `HKCC`.
- Vị trí autorun hay bị malware dùng: `…\CurrentVersion\Run`, `RunOnce`, `HKLM\SYSTEM\CurrentControlSet\Services`, Scheduled Tasks, thư mục Startup, Winlogon `Userinit`/`Shell`.
- **Bẫy hay gặp:** script phản ứng chạy bằng SYSTEM thì `HKCU` là hive của SYSTEM, không phải của người dùng. Muốn xóa autorun của user phải tìm trong `HKU\<SID>` (đã xử lý trong [edr-response.ps1](../../automation/active-response/edr-response.ps1)).

## 3. Event log: các Event ID phải thuộc

| Log | ID | Ý nghĩa |
|---|---|---|
| Security | 4624 / 4625 | Đăng nhập thành công / thất bại (Logon Type 2 local, 3 network, 10 RDP) |
| Security | 4688 | Tạo tiến trình (cần bật audit; có command line nếu bật thêm policy) |
| Security | 4720 / 4732 | Tạo user / thêm vào nhóm local (DET-07) |
| Security | 4698 | Tạo scheduled task (DET-04) |
| Security | 1102 | Xóa Security log, dấu hiệu xóa dấu vết |
| System | 7045 | Cài service mới |
| System | 7036 | Service đổi trạng thái (running/stopped) |
| System | 7031 / 7034 | Service bị chết bất thường (PERF-08, SP-03) |
| Application | 1000 / 1001 | Ứng dụng crash / báo cáo WER |
| Sysmon | 1, 3, 11, 13 | Tạo tiến trình, kết nối mạng, tạo file, sửa registry |
| PowerShell | 4104 | Script block logging (DET-06) |
| Defender | 1116 / 1117 | Phát hiện mối đe dọa / đã xử lý (DET-01) |
| Diagnostics-Performance | 100 | Thời gian khởi động máy, trường BootTime (ms) (PERF-04) |

Lọc nhanh bằng PowerShell: `Get-WinEvent -FilterHashtable @{LogName='System'; Id=7031,7034; StartTime=(Get-Date).AddDays(-3)}`.

## 4. Sysinternals

| Công cụ | Dùng khi test agent |
|---|---|
| **Process Explorer** | Cây tiến trình; tab Threads xem luồng nào ăn CPU; tab Handles và DLLs; cột "Verified Signer" kiểm tra chữ ký số; xem tiến trình có phải Protected (PPL) không |
| **Process Monitor** | Ghi mọi thao tác file, registry, process, network. Lọc theo `Process Name is wazuh-agent.exe`. Biết agent đọc/ghi gì, có bị Defender chặn không (kết quả `ACCESS DENIED`). Có *boot logging* để xem lúc khởi động |
| **Autoruns** | Xem mọi điểm tự khởi động; dùng cho DET-14 và kiểm tra gỡ cài đặt sạch (INST-09) |
| **Sigcheck** | Phiên bản và chữ ký của binary; phát hiện binary lẫn phiên bản sau khi upgrade hỏng (INST-06) |
| **ProcDump** | Lấy crash dump: `procdump -ma -e -x C:\dumps wazuh-agent.exe` hoặc gắn vào process đang chạy `procdump -ma -e <pid>` |

Crash dump toàn hệ thống cho mọi ứng dụng: cấu hình WER LocalDumps tại `HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting\LocalDumps` (`DumpType=2` là full dump).

## 5. Cài đặt MSI

| Lệnh | Ý nghĩa |
|---|---|
| `msiexec /i agent.msi /qn /l*v install.log PROP=value` | Cài im lặng, log chi tiết |
| `msiexec /x {ProductCode} /qn` | Gỡ |
| `msiexec /fa {ProductCode}` | Repair, cài lại mọi file |

Exit code cần thuộc: **0** thành công, **3010** thành công nhưng cần khởi động lại, **1603** lỗi nghiêm trọng (đọc log, tìm "Return value 3"), **1618** đang có cài đặt khác chạy, **1619** không mở được gói, **1641** đã khởi động lại máy.

MSI có cơ chế **rollback**: nếu thất bại giữa chừng thì hoàn tác. Đó là điều INST-06 kiểm tra.

## 6. Mạng và tường lửa

- `Test-NetConnection 10.10.10.10 -Port 1514`, `netstat -ano | findstr 1514`, `Get-NetTCPConnection -RemotePort 1514`.
- `New-NetFirewallRule` / `Remove-NetFirewallRule`; `netsh advfirewall export|import` để lưu và khôi phục toàn bộ chính sách.
- Quy tắc **allow** outbound thắng **default block**. Cách ly máy mà quên điểm này thì máy không thật sự bị cách ly.

## 7. Quyền và cơ chế bảo vệ

- Standard user, Administrator (qua UAC), SYSTEM, TrustedInstaller.
- **ACL** (`icacls`): `(F)` full, `(M)` modify, `(RX)` đọc và thực thi, `(W)` ghi; `(I)` là quyền kế thừa.
- **PPL (Protected Process Light):** tiến trình được bảo vệ, kể cả admin cũng không kill hay đọc bộ nhớ được. Defender và nhiều EDR chạy dạng PPL (antimalware), cần driver ELAM có chữ ký của Microsoft.

## 8. Crash dump và WinDbg (mức tester cần)

Agent có driver mà lỗi thì máy **màn hình xanh (BSOD)**. Tester phải thu được dump và tóm tắt được nó trước khi gửi lỗi, vì developer cần dump để sửa.

- **Bật dump:** *System Properties → Advanced → Startup and Recovery*: chọn *Kernel memory dump* hoặc *Complete memory dump*. File nằm ở `C:\Windows\MEMORY.DMP`, minidump ở `C:\Windows\Minidump\`.
- **Tạo crash có kiểm soát để luyện:** công cụ **NotMyFault** của Sysinternals (chỉ dùng trong VM).
- **Phân tích sơ bộ bằng WinDbg:**
  1. Mở WinDbg, *File → Open dump file*.
  2. Đặt symbol: `.symfix` rồi `.reload`.
  3. Chạy `!analyze -v`, đọc **BUGCHECK_CODE**, **MODULE_NAME / IMAGE_NAME** (driver gây lỗi) và **STACK_TEXT**.
  4. `lm vm <tên driver>` để xem phiên bản và thời gian build của driver đó.
- **Ghi vào bug report:** bugcheck code, module nghi ngờ, 5–10 dòng đầu của stack, phiên bản agent, thao tác ngay trước khi crash, đường dẫn tới file dump.
- **Dump của tiến trình (không phải cả máy):** ProcDump (mục 4) hoặc WER LocalDumps; mở bằng WinDbg cũng dùng `!analyze -v`.
