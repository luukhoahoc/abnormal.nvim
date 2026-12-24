# Spec: abnormal.nvim

## Goal

Một không gian vibecode kiểu desktop app nằm trong Neovim, ghép từ các plugin có sẵn và một lớp vỏ mới. Dùng hoàn toàn bằng bàn phím, bố cục đổi được, và công việc không mất khi đóng terminal.

## Scope

- In: bố cục đổi được và lưu được, thao tác hoàn toàn bằng phím, giữ việc khi đóng terminal (tmux, herdr, Neovim server), sidebar project, worktree và phiên, nhiều phiên song song, chat và duyệt qua `agentic.nvim`, xem và nhận xét diff qua `codediff.nvim` và `review.nvim`, khung browser có ghi chú qua `agent-browser`, thông báo, terminal theo worktree, một spec `lazy.nvim` để cài cả bộ, chạy được trên cấu hình dựa trên `tiny-nvim`
- Out: workflow spec, plan, review tự động, ACP client riêng, chat với API model không qua agent, kanban, knowledge base, trình duyệt thay cho Chrome hằng ngày (nhiều tab, extension, video), tự commit hoặc merge, Windows

## Acceptance criteria

Judge dạng `run <name>` là lệnh `nvim --headless -u NONE -l tests/run.lua <name>`, chạy file `tests/<name>_spec.lua`.

| ID | Criterion | Judge |
|---|---|---|
| AC-1 | Thêm một spec `lazy.nvim` là cài được cả bộ. Trước khi bấm phím mở, plugin không nạp module nào của nó | `run load`, và cài thử trên một bản sao cấu hình của tác giả |
| AC-2 | Có sáu bố cục Cockpit, Focus, Pair, Watch, Build, Web, mỗi bố cục một phím. Người dùng dời, co giãn, ẩn, hiện khung rồi lưu thành bố cục riêng, và khai báo được bố cục trong config. Terminal hẹp tự ẩn khung phụ. Đóng không gian thì cửa sổ cũ trở về như trước | `run layout` ở 80, 120 và 200 cột |
| AC-3 | Sidebar hiện project, worktree và phiên, mỗi phiên có trạng thái đang chạy, chờ duyệt, xong hoặc lỗi. Enter mở đúng phiên | `run sidebar` |
| AC-4 | Hai phiên ở hai worktree chạy cùng lúc, phiên bị ẩn vẫn chạy tiếp và file của phiên này không lẫn sang phiên kia | `run sessions`, và một lượt thật với omp |
| AC-5 | Từ sidebar tạo được phiên mới kèm worktree mới. Xóa worktree còn thay đổi chưa commit bị từ chối | `run worktree` |
| AC-6 | Khi một phiên bị ẩn xong hoặc chờ duyệt thì có thông báo, và một phím nhảy tới phiên đó | `run notify` |
| AC-7 | Mặc định agent giữ quyền theo cấu hình riêng của nó. Một phím bật chế độ hỏi từng bước, khi đó ghi file và chạy lệnh đều chờ duyệt. Chế độ hiện tại luôn hiện trên khung chat | `run approval`, và lượt thật với omp, Claude, Codex |
| AC-8 | Từ một phiên mở được diff của đúng worktree đó. Nhận xét trên dòng diff được đưa vào ô prompt của phiên, chưa tự gửi | `run review` |
| AC-9 | Terminal mở từ một phiên nằm đúng thư mục worktree và chạy tiếp khi ẩn | `run terminal` |
| AC-10 | Mở lại Neovim, sidebar còn project và phiên cũ, mở lại được phiên nếu agent hỗ trợ | `run restore` |
| AC-11 | Với `mouse=` (tắt chuột), mọi thao tác trong spec này làm được bằng phím và tìm được trong `Space jj`. Mọi khung chữ là buffer dùng được motion, search và yank. Phím mặc định không đè phím trong cấu hình Neovim, tmux và herdr của tác giả | `run keymaps` |
| AC-12 | Đóng hẳn cửa sổ terminal khi agent đang trả lời, trong tmux, trong herdr, và khi không dùng cả hai. Agent chạy xong lượt đó, mở lại thấy đủ nội dung | Script đóng terminal thật, chạy cả ba trường hợp |
| AC-13 | Trong herdr, sidebar của herdr hiện đúng trạng thái đang chạy, chờ duyệt hoặc rảnh của không gian này. Có nhiều phiên thì phiên chờ duyệt được ưu tiên | `herdr pane get` khi chạy thật |
| AC-14 | Giao diện thật giống wireframe ở các điểm: khối tin nhắn người dùng, dòng tool một hàng, diff có màu, thẻ duyệt, thanh tiêu đề cho biết khung đang có con trỏ, thanh trạng thái hiện `-- ABNORMAL --` thay cho Normal mode và đổi theo chế độ khi gõ hoặc chọn. Màu lấy từ colorscheme đang dùng | Tác giả so ảnh chụp với wireframe, với kanagawa và một theme sáng |
| AC-15 | Tác giả làm xong một tính năng thật trong không gian này mà không mở desktop app và không chạm chuột | Tác giả dùng thật và nhận xét |
| AC-16 | Trong Ghostty và kitty, khung browser hiện trang thật và tự cập nhật trong vòng 1 giây khi trang đổi. Mở URL, tải lại, lùi, tới, cuộn, bấm và điền đều bằng phím. Đổi bố cục hay mở bảng đè lên không để sót ảnh | `run browser`, và ảnh chụp thật trên hai terminal |
| AC-17 | Ghi chú được một phần tử hoặc một vùng. Trang hiện khung đánh số, ô prompt có số, tên, selector và lời ghi chú, kèm ảnh chụp trang có khung số. Chưa tự gửi | `run annotate`, và một lượt thật với omp nhận được ảnh |
| AC-18 | Agent dùng chung trang với người dùng. Agent bấm hoặc chuyển trang thì khung browser hiện đúng thay đổi đó | Lượt thật với omp |
| AC-19 | Khung browser chạy trong tmux, trong herdr và khi gắn lại từ terminal khác. Thoát Neovim thì Chromium ẩn tắt theo | Script mở, đóng và gắn lại thật, đếm tiến trình sau khi thoát |
| AC-20 | Terminal không hiện được ảnh hoặc máy chưa cài `agent-browser` thì khung browser nói rõ thiếu gì, các phần khác vẫn dùng bình thường | `run browser`, và chạy thật trong tmux tắt passthrough |

## Risks and constraints

- Hiển thị chat của `agentic.nvim` khác wireframe khá nhiều. Muốn đạt AC-14 phải viết phần hiển thị riêng từ sự kiện của nó, đây là phần tốn công nhất.
- Đặt chat của `agentic.nvim` vào cửa sổ riêng đã chạy được khi thử, nhưng plugin đó không hứa hỗ trợ cách dùng này.
- tmux, herdr và Neovim server giữ được việc khi đóng terminal. Tắt máy hoặc tắt chính các server đó thì lượt đang chạy mất, chỉ mở lại được phiên theo AC-10.
- Một pane của herdr chỉ báo được một trạng thái, nên nhiều phiên trong cùng Neovim phải gộp lại.
- Sidebar cần danh sách phiên và trạng thái từ module nội bộ của `agentic.nvim` (`session_registry`), không phải API công khai. Cần ghim phiên bản, và đề xuất API công khai cho tác giả plugin nếu cần.
- omp đang tự chạy shell theo cấu hình của tác giả. Chế độ hỏi từng bước cho omp phải nạp file cấu hình phủ lúc khởi động, nên bật hoặc tắt chế độ này có thể phải mở lại phiên.
- Claude và Codex chưa chạy hết một lượt prompt qua ACP trên máy đo, nên AC-7 với hai agent này chưa có dữ liệu.
- Khung browser cần `agent-browser` và Chromium. Trong tmux cần `allow-passthrough on` và `focus-events on`. Trong herdr cần `kitty_graphics = true`, mặc định đang tắt.
- Trang web là nội dung không tin cậy. Tên phần tử và chữ trên trang đi vào prompt, nên phải đánh dấu đó là dữ liệu của trang.
- Khung số của ghi chú là phần tử chèn thêm vào trang. Tải lại trang thì khung biến mất, và trang có thể bị ảnh hưởng nếu code của nó theo dõi DOM.
- Mỗi lần trang đổi là gửi lại cả ảnh. Trang có hoạt ảnh liên tục hoặc chạy qua SSH có thể chậm, chưa đo.
- `codediff.nvim` tự tải thư viện biên dịch sẵn từ GitHub ở lần chạy đầu.
- `tiny-nvim` ghi yêu cầu Neovim 0.13+, máy tác giả đang chạy 0.12.6. Plugin này nhắm 0.12+.
- Publish repo, commit và push cần tác giả đồng ý riêng.

## Open questions

Không còn câu hỏi mở. Tên `abnormal.nvim`, license MIT, Neovim 0.12+ và nhóm phím `<leader>j` là mặc định được đề xuất, duyệt gate này là chấp nhận chúng.
