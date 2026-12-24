# Plan: abnormal.nvim

## Approach

### Cách ghép

```text
omp / claude / codex
      │ ACP
agentic.nvim ── agents.lua ── store.lua ──┬── chat, sidebar, thanh trạng thái
 (phiên, quyền,   (điểm nối     (trạng thái  ├── thông báo, herdr
  khôi phục)       duy nhất)     từng phiên)  └── file lưu
agent-browser ── browser/ ── ghi chú và ảnh ──> prompt của phiên
codediff, review ── review.lua ── nhận xét ──> prompt của phiên
```

- `agents.lua` là file duy nhất đụng vào code nội bộ của `agentic.nvim`. Mọi phần khác chỉ đọc `store.lua`. Khi `agentic.nvim` đổi, chỉ phải sửa một file.
- `store.lua` là dữ liệu thuần, không gọi cửa sổ hay buffer, nên test được không cần agent.
- Mọi thao tác khai báo một lần trong `actions.lua`. Phím, bảng `Space jj` và trang `g?` đều sinh từ đó, nên không có thao tác nào thiếu phím.
- Khung browser và bố cục viết lại từ wireframe đã chạy được, tách thành module và thêm test.

### Đo trước khi viết plan

Chạy thật với omp, chi tiết ở `evidence/agentic-tap.md`.

| Giả định | Kết quả | Plan đổi gì |
|---|---|---|
| Hook công khai của `agentic.nvim` đủ để vẽ chat | **Sai**. Hook không có tool call và im lặng khi phát lại phiên cũ | Bọc `SessionManager:_build_handlers`, nơi mọi sự kiện đi qua |
| Phiên ẩn vẫn chạy và duyệt được | Đúng, hai phiên ở hai worktree chạy cùng lúc | Không đổi |
| Agent đọc được ảnh có ghi chú | Đúng, omp trả lời đúng nút đánh số và dòng lỗi | Gửi ảnh qua danh sách file có sẵn |
| Agent dùng chung trang | Đúng, omp bấm nút và đọc lại trang | Không đổi |
| Mở lại phiên cũ | Chỉ được khi thư mục hiện tại là worktree của phiên | Truyền đúng thư mục đã lưu khi mở lại |
| Sửa file có kèm diff | **Sai với omp**. omp gửi lệnh sửa dạng riêng của nó | Viết bộ đổi lệnh sửa của omp sang diff, không hiểu thì hiện nguyên văn |
| Claude Code chạy được | Đúng khi trỏ sang endpoint 3P tương thích Anthropic, không cần đăng nhập. Chế độ `default` hỏi trước khi ghi file và chạy lệnh | T9 thử Claude Code qua endpoint 3P |
| Codex chạy được | Đúng. Lỗi cũ là do tiến trình thử thiếu biến môi trường chứa key. Chế độ `read-only` hỏi trước, chế độ `agent` thì không | Chế độ hỏi của Codex dùng `read-only` |
| agy chạy được | Đúng, qua `agy acp`. Nó theo `toolPermission` trong config của agy, nên cần thư mục cấu hình riêng đặt `strict`. Mức `request-review` vẫn tự ghi file | Thêm agy vào T9 |

### Quyết định khó đổi về sau

1. **Phụ thuộc code nội bộ của `agentic.nvim`.** Ghim đúng commit `cbc1fc9`. Lúc mở, plugin kiểm tra các hàm nó cần, thiếu thì báo rõ và không chạy tiếp.
2. **File lưu `stdpath("data")/abnormal/state.json`.** Gồm project, worktree, mã phiên, agent, chế độ quyền, tiêu đề và bố cục tự lưu, có số phiên bản. Không lưu nội dung chat, vì agent đã giữ. Ghi qua file tạm rồi đổi tên để không hỏng khi tắt giữa chừng.
3. **Chỗ đặt worktree.** Mặc định là thư mục cạnh repo, tên `<repo>-<nhánh>`, đổi được trong config. Xóa bằng `git worktree remove` không kèm `--force`, và không xóa nhánh.
4. **Ba chế độ quyền cho mỗi phiên.** Plugin không sửa config của agent nào.

   | Chế độ | Claude Code | Codex | agy | omp |
   |---|---|---|---|---|
   | Theo agent (mặc định) | config sẵn có | config sẵn có | config sẵn có | config sẵn có |
   | Hỏi từng bước | `default` | `read-only` | thư mục cấu hình riêng với `strict` | file cấu hình phủ `always-ask` |
   | Toàn quyền | `bypassPermissions` | `agent-full-access` | `--dangerously-skip-permissions` | file cấu hình phủ `yolo` |

   - Một phím đổi chế độ cho phiên đang mở. Trong config có thể đặt chế độ mặc định riêng cho từng agent.
   - Khung chat luôn hiện chế độ. Toàn quyền có nhãn `FULL ACCESS` màu cảnh báo.
   - File lưu giữ chế độ của phiên, nên mở lại phiên vẫn đúng chế độ cũ.
   - Claude Code và Codex đổi ngay trong phiên. omp và agy phải khởi động lại tiến trình. Riêng chế độ hỏi của agy lưu lịch sử ở thư mục khác, nên bật hoặc tắt sẽ mở phiên mới trừ khi T9 tìm được cách dùng chung lịch sử.
5. **Khung browser cần `agent-browser`.** Mỗi Neovim dùng một phiên browser riêng, tắt theo Neovim.
6. **Chữ lấy từ trang web** luôn nằm trong khối ghi rõ là dữ liệu của trang khi đưa vào prompt.

### Test

- Test tự động dùng một agent giả nói đúng giao thức ACP, nên chạy lặp lại được và không tốn quota.
- Lượt thật với agent chỉ chạy ở các bước ghi rõ bên dưới, trên repo thử.
- Mỗi task xong khi test của nó đạt và ảnh chụp trên Ghostty đúng với wireframe.

### Cần tác giả

- **Cài kitty** (khoảng 82 MB) trước T14, vì AC-16 yêu cầu ảnh chụp trên cả hai terminal. Tác giả đã đồng ý, nhưng lệnh cài cần `sudo` nên tác giả phải tự chạy.
- **Cho phép commit trên máy** để mỗi task có mốc quay lại và bước review có phiên bản cố định. Push và đưa lên GitHub vẫn hỏi riêng.

## Riskiest slice

**Khung chat tự vẽ, nối với omp thật.** Đây là phần viết mới nhiều nhất và dựa vào code nội bộ của plugin khác. Làm T1 tới T4, rồi dừng cho tác giả xem.

| Bước | Đạt khi |
|---|---|
| P1 | Gửi prompt từ ô prompt, chữ của omp chảy dần vào khung chat của plugin |
| P2 | Tool call hiện một hàng và tự đổi trạng thái. Sửa file hiện diff có màu **trước khi** duyệt |
| P3 | Bấm `1` để duyệt, file đổi đúng. Bấm `3` để từ chối, file giữ nguyên |
| P4 | Hai phiên ở hai worktree chạy cùng lúc, chuyển qua lại không mất và không lẫn nội dung |
| P5 | Ảnh chụp đặt cạnh wireframe Cockpit, tác giả thấy giống |
| P6 | Chat dài 2.000 dòng vẫn cập nhật dưới 16 ms mỗi lần, con trỏ không nhảy khi đang đọc phía trên |

**Nếu không đạt:** dùng khung chat gốc của `agentic.nvim` đặt trong bố cục mới, cách này đã chạy được khi thử. Khi đó AC-14 phải đổi, nên quay lại hỏi tác giả ở gate `direction`.

**Dừng sớm:** nếu sau ba cách sửa mà P2 hoặc P6 vẫn không đạt thì chuyển sang phương án trên, không vá tiếp.

## Tasks

Đợt 1, bản proof

- [x] T1 (AC-1): Khung plugin, `lazy.lua` khai báo cả bộ plugin, lệnh `:Abnormal`, nạp trễ, agent giả cho test, `run load`
- [x] T2 (AC-3, AC-4): `agents.lua` và `store.lua`. Nhận sự kiện, trạng thái từng phiên, nhiều phiên theo worktree, kiểm tra phiên bản `agentic.nvim`, `run sessions`
- [x] T3 (AC-14): Khung chat. Khối người dùng, dòng tool, diff, thẻ duyệt, giữ vị trí đọc, bộ đổi lệnh sửa của omp
- [x] T4 (AC-2, AC-14): Bố cục Cockpit, ô prompt, thanh trạng thái `-- ABNORMAL --`, sidebar bản gọn. Chạy P1 tới P6, **dừng ở gate proof**

Đợt 2, dùng được hằng ngày

- [x] T5 (AC-2): Đủ sáu bố cục, dời, co giãn, ẩn, hiện, lưu, khai báo trong config, tự thu gọn, trả lại cửa sổ cũ, `run layout`
- [x] T6 (AC-3, AC-5): Sidebar đầy đủ, tạo phiên kèm worktree, xóa worktree an toàn, `run sidebar`, `run worktree`
- [x] T7 (AC-11): `actions.lua`, phím, bảng `Space jj`, trang `g?`, kiểm tra không đè phím của tác giả, `run keymaps`
- [x] T8 (AC-6, AC-13): Thông báo, nhảy tới phiên chờ, báo trạng thái cho herdr, `run notify`
- [x] T9 (AC-7): Ba chế độ quyền (theo agent, hỏi từng bước, toàn quyền), phím đổi, nhãn trên khung chat, `run approval`, lượt thật với omp, Codex, agy và Claude Code qua endpoint 3P
- [x] T10 (AC-8, AC-9): Diff đúng worktree, nhận xét vào prompt, terminal theo worktree, `run review`, `run terminal`
- [x] T11 (AC-10): File lưu và mở lại phiên đúng thư mục, `run restore`
- [x] T12 (AC-12): Lệnh mở và gắn lại, script đóng terminal thật trong tmux, herdr và Neovim server

Đợt 3, khung browser

- [x] T13 (AC-16, AC-20): Tách khung browser từ wireframe, cập nhật khi trang đổi, báo khi thiếu công cụ, `run browser`
- [x] T14 (AC-16, AC-19): Chạy trong Ghostty, kitty, tmux, herdr và khi gắn lại, đếm tiến trình sau khi thoát
- [x] T15 (AC-17, AC-18): Ghi chú kèm ảnh vào prompt, đánh dấu dữ liệu của trang, omp dùng chung trang, `run annotate`

Đợt 4, nghiệm thu

- [x] T16 (AC-1, AC-14): Cài thử trên bản sao cấu hình của tác giả, ảnh với kanagawa và một theme sáng, README hướng dẫn cài
- [ ] T17 (AC-15): Tác giả làm một tính năng thật chỉ bằng bàn phím và ghi nhận xét

## Assets and provenance

Tất cả đều là plugin hoặc công cụ cài riêng, không chép code vào repo.

| Thành phần | Phiên bản | License |
|---|---|---|
| `carlos-algms/agentic.nvim` | `cbc1fc9`, ghim | MIT |
| `esmuellert/codediff.nvim` | `5e9cbc1` | MIT |
| `georgeguimaraes/review.nvim` | `36de4cb` | Apache-2.0 |
| `jellydn/tiny-term.nvim`, `mini.pick` | bản trong `tiny-nvim` | ghi lại ở T1 |
| `vercel-labs/agent-browser` | 0.45.1 | Apache-2.0 |
| `ryuichi24/aero.nvim` | `e271253`, chỉ tham khảo cách làm sidebar | MIT |

Bảng dấu ghép ảnh trong khung browser lấy từ tài liệu kitty graphics protocol. Ảnh chụp trong `evidence/` là của wireframe, dùng dữ liệu mẫu.
