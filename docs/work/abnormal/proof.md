# Proof: abnormal.nvim

## Built

T1 tới T4 chạy thật với omp trong Ghostty: khung plugin, lớp nối `agentic.nvim`, khung chat tự vẽ, bố cục Cockpit với sidebar, ô prompt, khung thay đổi và thanh trạng thái.

| Bước | Kết quả | Đo được |
|---|---|---|
| P1 | Đạt | Câu trả lời của omp hiện dần qua 208 lần tăng, không hiện một cục |
| P2 | Đạt | Mỗi tool một hàng và tự đổi trạng thái. Diff có màu hiện trước khi duyệt |
| P3 | Đạt | Bấm `1` thì file đổi đúng và 2 test của repo thử đạt. Bấm `3` thì file không được tạo |
| P4 | Đạt | Hai phiên ở hai worktree chạy cùng lúc, chuyển qua lại 5 vòng. Không đường dẫn nào nằm ngoài worktree của phiên |
| P5 | Chờ tác giả | Ảnh thật cần được so với wireframe |
| P6 | Đạt | Chat 2.261 dòng, 247 lần cập nhật kèm vẽ màn hình: trung vị 0,55 ms, chậm nhất 5,89 ms. Vị trí đọc không dịch lần nào |

Chạy thử: `nvim -u docs/work/abnormal/try.lua`, rồi `Space jo`.

## Evidence

- `evidence/proof-run.md`
- `evidence/proof-ask.png`
- `evidence/proof-allowed.png`
- `evidence/proof-done.png`
- `evidence/proof-light.png`
- `evidence/proof-tmux.png`

## Sửa sau khi tác giả thử

| Tác giả thấy | Nguyên nhân | Đã sửa |
|---|---|---|
| Tên phiên và thanh trạng thái chớp | `agentic.nvim` và plugin cùng ghi một thanh tiêu đề, biểu tượng quay vẽ lại cả ba chỗ 8 lần mỗi giây | Chỉ plugin ghi thanh tiêu đề. Chỉ dòng `Working` trong chat còn chuyển động |
| Enter xuống dòng dù thanh trạng thái ghi là gửi | Enter chỉ gửi ở Normal mode | Enter gửi ở cả hai mode, `Ctrl-j` xuống dòng, gợi ý đổi theo mode |
| Gõ `/model` thành `/odelm` | Vẽ lại thanh trạng thái đúng lúc menu gợi ý mở làm con trỏ lùi một ký tự | Không vẽ lại lúc menu đang mở |
| Tên phiên phải lấy từ ACP | omp chỉ đặt tên qua ACP khi nhận `/rename` | Plugin gửi `/rename` sau lượt đầu và hiện đúng tên omp trả về |

## Learned

- omp có thể sửa nhiều file trong một lần xin duyệt. Thẻ duyệt giờ ghi tên mọi file.
- `agentic.nvim` gửi kèm tin đầu tiên trạng thái git của thư mục Neovim, có thể khác worktree của phiên. Plugin đổi sang đúng worktree khi gửi.
- Lần đầu tô màu một ngôn ngữ từng làm Neovim khựng 60 tới hơn 200 ms. Truy vấn màu giờ được nạp thành từng phần nhỏ, số đo nằm trong `evidence/proof-run.md`.
- Tiến trình omp chết thì mọi phiên của nó báo lỗi. Tin nhắn kế tiếp bật lại omp và nối tiếp đúng cuộc trò chuyện. Phần mở lại phiên sau khi tắt Neovim vẫn thuộc T11.
- Đã thử thêm phím `2`, theme sáng, tmux, herdr và một bản sao cấu hình `tiny-nvim` của tác giả. Bản đầy đủ của các mục này vẫn thuộc T9, T12, T14 và T16.
- Không cần dùng phương án khung chat gốc của `agentic.nvim`, nên AC-14 giữ nguyên.
