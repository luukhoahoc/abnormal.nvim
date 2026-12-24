# Brief: abnormal.nvim

## Problem

Claude Desktop, ChatGPT Desktop và Antigravity cho cảm giác vibecode nhờ mọi thứ nằm chung một chỗ: danh sách phiên bên trái, chat ở giữa, thay đổi và terminal bên phải, nhiều agent chạy cùng lúc. Người quen Neovim phải rời editor để có trải nghiệm đó.

Trong Neovim các mảnh này đã có nhưng nằm rời ở nhiều plugin. Chạy thử trên máy thật (`evidence/plugin-trials.md`) cho thấy

- `agentic.nvim` làm tốt phần chat, duyệt và nhiều phiên song song, mỗi phiên một thư mục. Nó không có sidebar liệt kê project, worktree và trạng thái từng phiên, và chỉ đặt chat ở bên phải, bên trái hoặc bên dưới.
- `codediff.nvim` có danh sách file thay đổi và diff hai cột. `review.nvim` thêm nhận xét trên dòng diff và cho lấy nhận xét ra qua callback.
- `aero.nvim` có gần đủ bố cục desktop trong một plugin, nhưng kèm nhiều phần ngoài nhu cầu (kanban, knowledge base, companion điện thoại), dự án còn rất mới và ghi file bị dư một dòng trống ở cuối.
- `tiny-nvim` đã có terminal, tìm file, chạy task, test, diagnostics và khôi phục session editor. Phần AI của nó là `sidekick.nvim`, mở CLI của agent trong một khung terminal.
- Chưa có mảnh nào cho xem trang web đang làm ngay trong Neovim, chỉ vào một chỗ rồi ghi chú cho agent.

Thiếu một lớp vỏ gắn các mảnh thành một không gian làm việc. Lớp vỏ đó cũng phải giữ được việc đang chạy khi cửa sổ terminal bị đóng, vì desktop app không mất phiên khi thu nhỏ hay đóng cửa sổ.

## Audience

Người dùng Neovim muốn vibecode cả ngày trong terminal. Người dùng đầu tiên là tác giả, với cấu hình dựa trên `tiny-nvim`, Neovim 0.12.6 trên Linux, agent chính là omp, Claude Code và Codex. Terminal khuyến nghị là Ghostty hoặc kitty vì khung browser cần terminal hiển thị được ảnh. Terminal khác vẫn dùng được mọi phần còn lại.

## Outcome

Mở Neovim, bấm một phím là có không gian giống desktop app: chọn phiên, chat với agent, xem agent đang làm gì, xem diff, nhận xét rồi gửi lại, xem trang web và ghi chú thẳng lên đó, chạy nhiều phiên cùng lúc.

- Mọi thao tác có phím. Không có việc nào cần chuột.
- Bố cục đổi được theo việc đang làm. Có sẵn sáu bố cục, người dùng tự sắp lại bằng phím cửa sổ quen thuộc của Neovim rồi lưu.
- Đóng terminal thì agent vẫn chạy. Mở lại là thấy đúng chỗ cũ, dù đang ở trong tmux, herdr hay không dùng cái nào.
- Mọi khung chữ là buffer Neovim, dùng motion, search và yank như bình thường. Khung browser là ảnh của trang thật, chọn phần tử bằng phím gợi ý và chọn vùng bằng Ctrl-v.

## Direction

`abnormal.nvim` là một bộ plugin được ghép sẵn cộng với một lớp vỏ viết mới. Với mỗi phần của desktop app, đi theo thứ tự: dùng plugin có sẵn, chỉnh bằng cấu hình và API, và chỉ viết mới khi hai cách trên không đủ, dựa trên code của plugin đã có nếu license cho phép.

| Phần của desktop app | Lấy từ đâu |
|---|---|
| Chat, duyệt lệnh, đổi model và agent, khôi phục phiên | `agentic.nvim` |
| Danh sách thay đổi, diff hai cột, stage và bỏ từng hunk | `codediff.nvim` |
| Nhận xét trên diff rồi gửi cho agent | `review.nvim`, nối thêm bằng code mới |
| Terminal, chạy task, test | `tiny-term.nvim`, `overseer.nvim`, `neotest` trong `tiny-nvim` |
| Tìm file, picker | `fff.nvim`, `mini.pick` trong `tiny-nvim` |
| **Khung browser**: chạy trang, bấm, điền, chụp trang | `agent-browser` (Apache-2.0) điều khiển một Chromium ẩn. Agent dùng chung trang đó qua cùng lệnh |
| **Khung browser**: hiện trang trong Neovim, ghi chú lên phần tử hoặc vùng rồi đưa vào prompt | **Viết mới**, vẽ bằng kitty graphics protocol |
| Sidebar project, worktree, phiên và trạng thái | **Viết mới**, tham khảo dashboard của `aero.nvim` (MIT) |
| Bố cục đổi được và lưu được | **Viết mới**. Bố cục là một bảng dữ liệu, chat của `agentic.nvim` nằm trong cửa sổ do plugin tạo |
| Giao diện chat (khối tin nhắn, dòng tool, thẻ duyệt) | **Viết mới** phần hiển thị, lấy sự kiện từ `agentic.nvim` |
| Tìm và chạy mọi thao tác từ một ô (`Space jj`) | **Viết mới**, dùng `mini.pick` nếu đủ |
| Giữ việc khi tắt terminal | tmux hoặc herdr khi đang ở trong đó. Ngoài ra dùng Neovim server và `--remote-ui` có sẵn |
| Trạng thái agent trên sidebar của herdr | **Viết mới**, gọi `herdr pane report-agent` |
| Báo khi agent xong hoặc chờ duyệt, nhảy tới phiên đó | **Viết mới**, dùng hook của `agentic.nvim` |

### Khung browser

![Khung browser cạnh chat, nút Sign in có ghi chú số 1](evidence/wireframe-web.png)

Trang web đang làm hiện ngay cạnh chat. Người dùng chỉ vào chỗ cần sửa, viết ghi chú, rồi gửi cho agent mà không rời Neovim.

1. Mở bố cục Web bằng `Space j6`, hoặc bật riêng khung browser bằng `Space jb`.
2. Dùng trang bằng phím. `o` mở URL, `f` bấm hoặc điền, `J` `K` cuộn, `H` `L` lùi và tới, `r` tải lại.
3. Ghi chú bằng `a` rồi chọn chữ cái trên phần tử, hoặc `Ctrl-v` chọn một vùng rồi `a`. `x` xóa hết ghi chú.
4. Trang hiện khung đánh số. Ô prompt nhận số, tên phần tử, selector, lời ghi chú và ảnh chụp trang. Người dùng đọc lại rồi mới gửi.
5. Agent dùng chung trang đó, nên sửa xong có thể tự mở lại và bấm thử. Người dùng thấy thay đổi ngay trong khung. `y` copy lệnh để agent vào đúng trang.

`agent-browser` chạy Chromium ẩn và thao tác trên trang. Phần viết mới là vẽ trang trong Neovim, phím gợi ý, ghi chú và đưa vào prompt. Chromium ẩn dùng profile tạm, tách khỏi trình duyệt hằng ngày, nên trang cần đăng nhập phải đăng nhập lại.

Wireframe đã chạy được các bước trên với trang thật, trừ gửi ảnh cho agent và agent thật tự dùng trang. Kết quả đo nằm ở [browser-trials.md](evidence/browser-trials.md).

### Các hướng đã loại

- Viết lại toàn bộ (bản brief trước). Làm lại chat, diff và ACP client mà các plugin trên đã có.
- Đưa workflow spec, plan, test, review vào plugin. Agent đã có skill và workflow riêng, plugin chỉ lo phần giao diện.
- Dùng thẳng hoặc fork `aero.nvim`. Nhanh có bố cục nhất, nhưng phải gánh khoảng 38 nghìn dòng Lua của một dự án một tác giả, và phần chat kém `agentic.nvim` ở chỗ thẻ duyệt không hiện nội dung sửa.
- Chỉ dùng `sidekick.nvim`. Mỗi agent là một TUI trong khung terminal, nên lịch sử chat không phải buffer Neovim.
- Dùng `terminal-browser` cho khung browser. Nó có sẵn chế độ nhúng và chọn phần tử, nhưng chạy bằng Electron, bật telemetry mặc định và phải cài thêm. Mới đọc README, chưa chạy thử.
