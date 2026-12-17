# 05. Kiểm thử hiệu năng và độ ổn định

## 1. Các loại test

| Loại | Câu hỏi | Ví dụ |
|---|---|---|
| Baseline | Máy *không có* agent dùng bao nhiêu tài nguyên? | PERF-01 |
| Load | Dưới tải bình thường đến cao, agent dùng bao nhiêu? | PERF-03 |
| Stress | Quá tải thì agent hỏng thế nào, có tự phục hồi không? | OFF-05, OFF-10 |
| Soak / endurance | Chạy lâu có rò rỉ bộ nhớ, handle, file không? | PERF-08/09 |
| Spike | Tăng đột ngột (ví dụ quét toàn bộ) thì sao? | PERF-05 |

## 2. Phương pháp chuẩn

1. Môi trường cố định: cùng VM, cùng snapshot, tắt Windows Update, không chạy gì khác.
2. Chờ ổn định (warm-up) 10 phút sau khi khởi động.
3. Đo baseline rồi đo có agent, **cùng điều kiện**.
4. Lặp ít nhất 3 lần; báo cáo **mean, p95, max** và độ lệch giữa các lần.
5. So với ngưỡng đã thống nhất trước khi đo (REQ-PERF trong test plan), không đặt ngưỡng sau khi thấy kết quả.
6. Lưu dữ liệu thô (CSV, ETL) làm bằng chứng.

## 3. Chỉ số và bẫy thường gặp

| Chỉ số | Lưu ý |
|---|---|
| CPU | `\Process(x)\% Processor Time` tính theo **một lõi**, nên trên máy 4 lõi có thể lên 400 %. Phải chia cho số lõi. Script trong repo đã chuẩn hóa về 0–100 % toàn máy |
| Bộ nhớ | **Working Set** gồm cả trang dùng chung và có thể bị Windows thu hồi; **Private Bytes** là phần riêng của tiến trình. Rò rỉ bộ nhớ nhìn vào Private Bytes tăng đều theo thời gian |
| Handle / thread / fd | Tăng mãi không giảm là rò rỉ tài nguyên |
| Disk I/O | Byte/giây và số thao tác/giây; ghi log quá nhiều làm chậm máy |
| Boot time | Event 100 (BootTime, ms) hoặc trace WPR khi khởi động |
| Độ trễ phát hiện | p95 quan trọng hơn trung bình, vì người dùng thấy những lần chậm nhất |

Công cụ đo cũng tốn tài nguyên. Lấy mẫu mỗi 5 giây là đủ cho test thường, 60 giây cho soak.

## 4. Windows Performance Recorder (WPR) và Analyzer (WPA)

Cài từ Windows ADK (chọn Windows Performance Toolkit).

```
wpr -profiles                           # liệt kê profile có sẵn
wpr -start CPU -start DiskIO -filemode  # bắt đầu ghi
...                                     # tạo tải
wpr -stop agent-load.etl                # dừng và lưu
```

Trong WPA: mở **CPU Usage (Sampled)**, lọc theo tiến trình agent, xem cây stack để biết hàm nào ăn CPU; **Disk Usage** để xem file nào bị đọc ghi nhiều. Với khởi động máy dùng chế độ boot trace của WPR (`wpr -boottrace …`; xem `wpr -?` để có cú pháp đúng với phiên bản của bạn), sau đó dùng **Boot Phases** trong WPA.

Thay thế nhẹ hơn: `typeperf`, `Get-Counter`, Performance Monitor (perfmon) với Data Collector Set.

## 5. Linux: perf và sysstat

```
perf stat -p <pid> -- sleep 60          # chu kỳ CPU, context switch, page fault
perf top -p <pid>                       # hàm nóng theo thời gian thực
perf record -g -p <pid> -- sleep 30     # ghi stack
perf report                             # phân tích; có thể vẽ flame graph
pidstat -u -r -d -p <pid> 5             # CPU, bộ nhớ, I/O theo chu kỳ
```

## 6. Phân tích tự động trong repo

```
python -m edrtest.perf_analysis summary agent.csv --baseline baseline.csv
python -m edrtest.perf_analysis summary soak.csv --trend --growth-max 10
python -m edrtest.perf_analysis latency latency.csv --p95-max 60
```

Lệnh trả mã thoát 1 nếu vượt ngưỡng, nên có thể đưa vào CI hoặc pipeline kiểm thử hằng đêm.

## 7. Cách phát hiện rò rỉ bộ nhớ khi soak

So sánh trung bình 10 % mẫu đầu và 10 % mẫu cuối (`growth_percent`). Tăng nhẹ rồi đi ngang là bình thường (cache đầy dần); tăng tuyến tính suốt 72 giờ là rò rỉ. Khi nghi ngờ: lấy dump ở đầu và cuối để developer so sánh, kèm biểu đồ Private Bytes theo thời gian.
