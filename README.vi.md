<div align="center">

<img src="assets/logo.svg" width="128" alt="logo abnormal.nvim: chữ a có nét sổ là một con trỏ xanh nghiêng">

# abnormal.nvim

**Normal mode was never enough.**

Chỗ làm việc cho các coding agent ngay trong Neovim, bố cục như một app desktop

[![Neovim 0.12+](https://img.shields.io/badge/Neovim-0.12%2B-76946A?style=for-the-badge&logo=neovim&logoColor=DCD7BA&labelColor=2A2A37)](https://neovim.io)
[![Last commit](https://img.shields.io/github/last-commit/luukhoahoc/abnormal.nvim?style=for-the-badge&color=7E9CD8&labelColor=2A2A37)](https://github.com/luukhoahoc/abnormal.nvim/commits/main)
[![License](https://img.shields.io/github/license/luukhoahoc/abnormal.nvim?style=for-the-badge&color=957FB8&labelColor=2A2A37)](LICENSE)

[Tính năng](#-tính-năng) ·
[Cài đặt](#-cài-đặt) ·
[Bắt đầu nhanh](#-bắt-đầu-nhanh) ·
[Phím tắt](#-phím-tắt) ·
[Cấu hình](#-cấu-hình) ·
[Khắc phục sự cố](#-khắc-phục-sự-cố)

[English](README.md) · Tiếng Việt

</div>

<p align="center">
  <a href="https://cdn.jsdelivr.net/gh/LuuKhoaHoc/abnormal.nvim@7dbac4968d22c720ae028ea9628d24880a6150d9/demo/abnormal-vi.mp4"><img src="https://raw.githubusercontent.com/LuuKhoaHoc/abnormal.nvim/7dbac4968d22c720ae028ea9628d24880a6150d9/demo/abnormal-vi.webp" alt="Tên plugin, bấm Space j n để tới phiên đang chờ, cho phép Claude Code sửa file bằng một phím, và 1,1 ms để chuyển phiên" width="960"></a>
  <br>
  <sub><a href="https://cdn.jsdelivr.net/gh/LuuKhoaHoc/abnormal.nvim@7dbac4968d22c720ae028ea9628d24880a6150d9/demo/abnormal-vi.mp4">Xem phim 44 giây có tiếng</a> · nhạc: “Tech Live”, Kevin MacLeod (incompetech.com), <a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a>, chỉnh nhịp 124 → 120 BPM và trộn thêm tiếng động</sub>
</p>

Màn hình trong phim là chạy thật: plugin cùng Claude Code, Codex và omp trên một dự án mẫu, cả ba dùng chung một model (`gpt-6-luna`) qua [router-mux](https://github.com/LuuKhoaHoc/router-mux). Cảnh “trước đó” là hình vẽ minh họa. Con số 1,1 ms là trung vị của 200 lần nhảy tới phiên đang cần bạn, đo trong Neovim tới lúc màn hình vẽ lại, chưa tính thời gian terminal vẽ (31/12/2026, Ryzen 5 5600H).

![Bên trái là bảy phiên, ở giữa là một cuộc trò chuyện đang chờ trả lời, bên phải là các thay đổi, với dữ liệu mẫu](docs/work/abnormal/evidence/polish-dark.png)

Hai agent đang chạy, một agent bị lỗi, một agent đang chờ bạn trả lời. Bấm `Space jn` là bạn vào ngay phiên đang cần mình.

Chạy Claude Code, Codex, omp và agy song song, mỗi agent trong một git worktree riêng. Trả lời chúng, xem chúng đã sửa gì, và ghi chú lên chính trang web bạn đang làm, tất cả bằng bàn phím.

> [!NOTE]
> Plugin còn mới, các tùy chọn và phím tắt còn có thể đổi. Đã thử trên Linux với Ghostty và kitty.

## ✨ Tính năng

- 🗂️ Nhiều phiên cùng lúc, gom theo việc chúng cần ở bạn: đang chờ, đang chạy, lỗi hoặc đã xong
- 🌿 Mở phiên trên nhánh bất kỳ, trong worktree riêng, không đụng vào file bạn đang mở
- ✅ Xem diff của thay đổi trước khi cho phép, trả lời bằng `1`, `2` hoặc `3`
- 🔀 Đổi agent hoặc đổi model ngay từ ô nhập, bằng `/agent` và `/model`
- 🔍 Một khung liệt kê mọi thay đổi trong worktree, và chế độ review hai cột có ghi chú gửi lại cho agent
- 🌐 Một trang web thật trong một khung. Đính ghi chú đánh số lên một nút, agent nhận được phần tử đó kèm ảnh chụp
- 🪟 Sáu bố cục có sẵn, và bố cục của riêng bạn khai bằng dữ liệu thuần. Mỗi khung là một cửa sổ Neovim bình thường
- 🔌 Agent vẫn chạy tiếp sau khi bạn đóng terminal, phiên vẫn còn sau khi khởi động lại
- 🎨 Dùng màu của colorscheme bạn đang xài, sáng hay tối đều được
- 💤 Chưa mở thì chưa nạp gì cả

## 📋 Yêu cầu

- Neovim 0.12 trở lên
- git
- Ít nhất một agent:

| Agent | Cần có |
|---|---|
| [Claude Code](https://github.com/anthropics/claude-code) | Node.js và đã đăng nhập. Adapter được chạy qua `npx` |
| [Codex](https://github.com/openai/codex) | Node.js và đã đăng nhập. Adapter được chạy qua `npx` |
| [omp](https://github.com/can1357/oh-my-pi) | Lệnh `omp` |
| agy | Lệnh `agy` |

Riêng khung trình duyệt cần thêm [agent-browser](https://github.com/vercel-labs/agent-browser) và một terminal hỗ trợ kitty graphics protocol cùng Unicode placeholders, ví dụ [Ghostty](https://ghostty.org) hoặc [kitty](https://sw.kovidgoyal.net/kitty/). Các phần còn lại chạy được trên mọi terminal.

## 📦 Cài đặt

Với [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "luukhoahoc/abnormal.nvim",
  cmd = "Abnormal",
  keys = {
    { "<leader>jo", "<Cmd>Abnormal<CR>", desc = "Open or leave abnormal.nvim" },
  },
  opts = {
    agent = "claude", -- hoặc "codex", "omp", "agy"
  },
}
```

Các plugin mà nó dựa vào được cài kèm, đúng phiên bản đã thử.

<details>
<summary>Cài từ bản clone trên máy</summary>

<br>

Dùng `dir` thay cho tên:

```lua
{
  dir = "~/path/to/abnormal.nvim",
  -- phần còn lại như trên
}
```

lazy.nvim không tự xem bên trong thư mục local. Chạy `:Lazy update abnormal.nvim` một lần rồi mở lại Neovim.

</details>

## 🚀 Bắt đầu nhanh

1. Mở Neovim trong một dự án git rồi bấm `Space jo`.
2. Gõ việc bạn muốn làm và bấm `Enter`.
3. Khi agent hỏi xin phép, bấm `Esc`, rồi `1`, `2` hoặc `3`.
4. Xem các thay đổi ở bên phải. Bấm `Space jd` để sang đó và `c` để ghi chú trên một dòng.
5. Bấm `Space jo` để quay lại file của bạn. Agent vẫn chạy, và sẽ có thông báo khi nó cần bạn.

`Space` ở đây là phím leader của bạn. Khi mở ra, con trỏ nằm trong ô nhập, nên bấm `Esc` trước các phím bắt đầu bằng `Space`.

## 🎹 Phím tắt

Bấm `g?` trong workspace để xem toàn bộ phím, hoặc `Space jj` để tìm phiên hay thao tác theo tên.

| Phím | Tác dụng |
|---|---|
| `Space jo` | Mở hoặc rời workspace |
| `Space jj` | Tìm phiên hoặc thao tác |
| `Space jn` | Phiên tiếp theo đang cần bạn |
| `Space ja` | Phiên mới trong worktree này |
| `Space jA` | Phiên mới với agent khác |
| `Space jg` | Phiên mới trên nhánh khác |
| `Space jM` | Chọn model |
| `Space jm` | Đổi quyền |
| `Space jx` | Dừng agent |
| `Space jr` | Review thay đổi theo hai cột |
| `Space jz` | Phóng to khung này, bấm lại để thu về |

Phím nào bạn đã tự map thì vẫn giữ nguyên của bạn. Thao tác tương ứng vẫn dùng được qua lệnh, ví dụ `:Abnormal zoom`.

<details>
<summary>Khung và bố cục</summary>

<br>

| Phím | Tác dụng |
|---|---|
| `Space js` | Danh sách phiên |
| `Space jc` `Space jp` | Trò chuyện, ô nhập |
| `Space jd` | Thay đổi |
| `Space je` `Space jt` | Code, terminal |
| `Space jb` | Trình duyệt |
| `Space j1` đến `Space j6` | Cockpit, Focus, Pair, Watch, Build, Web |
| `Space jl` | Bố cục kế tiếp |
| `Space jw`, rồi `Space j7` | Lưu cách sắp xếp hiện tại, rồi dùng lại |
| `Space jq` | Rời terminal, agent vẫn chạy |

Phím của một khung bên sẽ mở khung đó hoặc nhảy tới nó. Bấm ngay trong khung thì đóng khung.

</details>

<details>
<summary>Trong ô nhập và khung trò chuyện</summary>

<br>

| Phím | Tác dụng |
|---|---|
| `Enter` | Gửi |
| `Ctrl-j` | Xuống dòng |
| `/` | Các lệnh của agent |
| `1` `2` `3` | Trả lời agent, ở khung trò chuyện hoặc khi ô nhập đang trống |
| `Ctrl-c` | Dừng agent |
| `i` | Từ khung trò chuyện sang ô nhập |
| `Enter` trong khung trò chuyện | Mở hoặc đóng chi tiết của một bước |
| `[[` `]]` | Lượt trước, lượt sau |

</details>

<details>
<summary>Trong khung danh sách phiên</summary>

<br>

| Phím | Tác dụng |
|---|---|
| `Enter` | Mở phiên |
| `n` | Phiên mới trong worktree này |
| `w` | Phiên mới trên nhánh khác |
| `s` | Gom theo trạng thái hoặc theo dự án |
| `x` | Đóng phiên |
| `D` | Xóa worktree. Git sẽ từ chối nếu còn thay đổi chưa commit |

</details>

<details>
<summary>Trong khung thay đổi</summary>

<br>

| Phím | Tác dụng |
|---|---|
| `c` | Ghi chú trên dòng hoặc vùng chọn |
| `Enter` | Mở file tại dòng đó |
| `]c` `[c` | Thay đổi kế tiếp, thay đổi trước |

</details>

<details>
<summary>Trong khung trình duyệt</summary>

<br>

| Phím | Tác dụng |
|---|---|
| `o` | Mở một địa chỉ, một cổng local như `3000`, hoặc một file |
| `f` | Gắn chữ cái lên mọi thứ dùng được, rồi bấm vào hoặc gõ vào đó |
| `a` | Đính ghi chú lên một phần tử, hoặc lên vùng chọn bằng `Ctrl-v` |
| `x` | Gỡ các ghi chú khỏi trang |
| `Enter` | Bấm Enter trên trang |
| `J` `K` | Cuộn |
| `r` `H` `L` | Tải lại, lùi, tới |
| `y` | Chép lệnh để agent hoặc shell dùng chung đúng trang đó |

</details>

### Lệnh

| Lệnh | Tác dụng |
|---|---|
| `:Abnormal` | Mở hoặc rời workspace |
| `:Abnormal open [dir]` | Vào phiên mới nhất của một thư mục, chưa có thì tạo |
| `:Abnormal new [dir]` | Tạo phiên trong một thư mục |
| `:Abnormal add` | Đưa dòng hiện tại hoặc các dòng đang chọn vào ô nhập |
| `:Abnormal add file` | Đưa file vào ô nhập |
| `:Abnormal add problems` | Đưa các cảnh báo của language server và linter về file vào ô nhập |

Mấy lệnh này không có phím riêng. Ví dụ tự gán:

```lua
vim.keymap.set({ "n", "x" }, "<leader>as", ":Abnormal add<CR>", { silent = true, desc = "Send to the agent" })
```

## 📖 Cách dùng

### Agent và model

Gõ `/agent` trong ô nhập để mở phiên với agent khác, hoặc `/agent codex` để khỏi qua danh sách. Đó là một cuộc trò chuyện mới trong cùng thư mục, còn cuộc đang dở vẫn nằm trong danh sách phiên.

`/model` liệt kê các model của agent, còn `/model haiku` thì tìm sẵn theo chữ đó. Lựa chọn chỉ áp dụng cho phiên này, và vẫn còn khi bạn tiếp tục nó sau này.

### Quyền

`Space jm` xoay vòng ba mức. Thanh trạng thái luôn hiện mức đang dùng, và nó có hiệu lực từ tin nhắn kế tiếp.

| Mức | Agent làm gì |
|---|---|
| own rules | Theo đúng cấu hình của chính nó. Đây là mặc định, và có thể đã là toàn quyền |
| asks first | Chờ bạn trước khi ghi file hoặc chạy lệnh |
| `FULL ACCESS` | Không bao giờ hỏi |

Nếu agent không xác nhận đã đổi mức, tin nhắn của bạn sẽ không được gửi. Không thao tác nào ở đây sửa cấu hình của agent. Riêng agy, chế độ hỏi trước dùng một thư mục thiết lập thứ hai trong `stdpath("state")`, có link tới đăng nhập và lịch sử thật. Muốn được hỏi ngay từ đầu thì đặt `permission = "ask"`.

### Nhánh

`Space jg` liệt kê các nhánh của bạn, mới nhất ở trên, kèm nhánh của remote tính đến lần `git fetch` gần nhất. Nhánh đang được checkout ở đâu thì phiên mở tại đó. Nhánh khác thì có thư mục riêng nằm cạnh dự án. Gõ một tên chưa có để tạo nhánh mới, rồi chọn nó bắt đầu từ đâu.

Những file git bỏ qua, như `.env` và `node_modules`, không được chép sang.

### Review

Khung thay đổi hiện đúng những gì git thấy trong worktree của phiên đang mở, gồm cả file mới. Ghi chú của bạn được đưa vào ô nhập, và chưa gửi gì cho tới khi bạn gửi.

`Space jr` mở cùng các thay đổi đó theo hai cột bằng [codediff.nvim](https://github.com/esmuellert/codediff.nvim) và [review.nvim](https://github.com/georgeguimaraes/review.nvim). Ở đó `i` thêm ghi chú, còn `q` đưa tất cả vào ô nhập rồi quay về. Lần đầu chạy, codediff.nvim tải một thư viện nhỏ từ GitHub.

### Trình duyệt

![Một ghi chú trên nút và một ghi chú trên một vùng, cùng phần nội dung chúng thêm vào ô nhập](docs/work/abnormal/evidence/browser-notes.png)

`Space j6` đặt một trang thật cạnh khung trò chuyện. Trang đến từ một Chromium chạy ẩn với profile trống riêng, và khung bám theo nó, kể cả khi agent thay đổi trang.

Mỗi ghi chú thêm vào ô nhập số thứ tự, phần tử, selector của nó và lời bạn viết. Agent còn nhận một ảnh chụp có đánh số và lệnh để dùng chung đúng trang đó. Chữ lấy từ trang được đặt giữa cặp thẻ `<page-data>`, kèm một dòng dặn agent coi đó là dữ liệu.

### Đóng terminal

Mở workspace bằng lệnh `abnormal` thì agent vẫn chạy khi cửa sổ đóng:

```sh
ln -s ~/.local/share/nvim/lazy/abnormal.nvim/bin/abnormal ~/.local/bin/abnormal

abnormal            # thư mục này
abnormal ~/code/app # thư mục khác
```

Đóng cửa sổ hoặc bấm `Space jq`, rồi chạy lại `abnormal` để quay về đúng màn hình đó. `:qa` thì tắt Neovim cùng các agent. Trong tmux và herdr, lệnh này mở Neovim bình thường, vì hai công cụ đó vốn đã giữ cho nó chạy. Neovim bạn tự mở bên ngoài các cách trên sẽ kết thúc cùng terminal.

### Phiên cũ

Các phiên lần trước nằm chờ dưới mục `EARLIER` trong danh sách phiên, và phiên mới nhất của thư mục hiện tại tự mở ra. Bấm `Enter` để khởi động agent của phiên khác, nó tiếp tục đúng cuộc trò chuyện, worktree và quyền cũ. Danh sách giữ 50 phiên mới nhất.

Danh sách lưu trong `stdpath("data")/abnormal/state.json`. File này chỉ giữ thư mục và tiêu đề, không giữ tin nhắn.

### Thông báo

Phiên đang khuất sẽ báo một tin khi nó xong hoặc khi cần bạn. Khi Neovim không được focus, terminal nào hỗ trợ sẽ hiện thông báo trên desktop. Trong herdr, sidebar của nó hiện trạng thái của workspace.

## 🔧 Cấu hình

Chỉ cần khai những gì bạn muốn đổi. Đây là các tùy chọn hay dùng nhất, kèm giá trị mặc định:

```lua
opts = {
  agent = "omp",

  -- "agent" giữ luật riêng của agent, "ask" bắt nó hỏi trước mọi bước, "full" không bao giờ hỏi.
  permission = "agent",

  -- Cockpit, Focus, Pair, Watch, Build, Web, hoặc bố cục của bạn.
  layout = "Cockpit",
  layouts = {},

  -- Worktree mới đặt ở đâu. root là thư mục của worktree chính.
  worktree_path = function(root, branch)
    return root .. "-" .. branch:gsub("/", "-")
  end,

  -- Tùy chọn thêm cho agentic.nvim.
  agentic = {},
}
```

[`lua/abnormal/config.lua`](lua/abnormal/config.lua) có đầy đủ.

<details>
<summary>Quyền riêng cho một agent</summary>

<br>

```lua
opts = {
  permission = "ask",
  agents = {
    omp = { permission = "full" },
  },
}
```

</details>

<details>
<summary>Thêm agent khác</summary>

<br>

Agent nào nói [Agent Client Protocol](https://agentclientprotocol.com) thì chỉ cần khai lệnh chạy và cách đổi quyền của nó. `args` thay cho tham số, còn `mode` là một session mode của agent.

```lua
opts = {
  agents = {
    my_agent = {
      command = "my-agent",
      args = { "acp" },
      permissions = {
        agent = {},
        ask = { mode = "default" },
        full = { args = { "acp", "--yes" } },
      },
    },
  },
}
```

Agent không có mức nào thì bỏ mức đó ra, nhưng giữ lại `agent = {}`.

</details>

<details>
<summary>Bố cục của riêng bạn</summary>

<br>

Một bố cục là một cây gồm hàng và cột. Bố cục của bạn nhận các phím từ `Space j8` trở đi, còn bố cục trùng tên với bố cục có sẵn thì thay thế nó.

```lua
opts = {
  layout = "Review",
  layouts = {
    {
      name = "Review",
      -- size là số ô, hoặc tỉ lệ khi nhỏ hơn 1. min ẩn khung trên màn hình hẹp hơn.
      tree = { "row", { "changes", min = 100 }, { "col", { "chat" }, { "prompt", size = 5 }, size = 0.4 } },
    },
  },
}
```

Khung nào không vừa terminal hẹp sẽ quay lại khi terminal rộng ra. Các khung gồm `sessions`, `chat`, `prompt`, `changes`, `code`, `terminal`, `browser` và `blank`.

</details>

<details>
<summary>tmux và herdr</summary>

<br>

Khung trình duyệt cần các thiết lập sau:

| Chạy trong | Thiết lập |
|---|---|
| tmux | `set -g allow-passthrough on` và `set -g focus-events on` |
| herdr | `kitty_graphics = true` trong mục `[terminal]` |

</details>

### Màu sắc

Mọi màu đều lấy từ colorscheme của bạn và đổi theo nó. Workspace tự chỉnh các nhãn của nó cho tới khi dễ đọc.

![Cùng dữ liệu mẫu với một colorscheme sáng](docs/work/abnormal/evidence/polish-light.png)

## 🩹 Khắc phục sự cố

<details>
<summary>Phím bắt đầu bằng Space lại gõ ra chữ</summary>

<br>

Bạn vẫn đang ở trong ô nhập. Bấm `Esc` trước. Trong khung terminal thì bấm `Ctrl-\` rồi `Ctrl-n`.

</details>

<details>
<summary>Claude Code báo "Authentication required"</summary>

<br>

Claude Code chưa đăng nhập. Chạy `claude auth login` trong terminal, rồi gửi lại tin nhắn.

</details>

<details>
<summary>Menu lệnh che mất ô nhập</summary>

<br>

noice.nvim tự vẽ menu đó và luôn đặt nó dưới con trỏ. Trả nó về cho Neovim thì menu sẽ mở phía trên ô nhập:

```lua
{ "folke/noice.nvim", opts = { popupmenu = { enabled = false } } }
```

</details>

<details>
<summary>Thiếu một agent trong danh sách của <code>/agent</code></summary>

<br>

Danh sách chỉ có các agent mà Neovim tìm thấy lệnh. Với Claude Code và Codex, lệnh đó là `npx`. Kiểm tra bằng `:echo executable("npx")`, có thì in ra `1`.

</details>

<details>
<summary>Khung trình duyệt trống trơn</summary>

<br>

Khung sẽ ghi đang thiếu gì. Cài trình duyệt bằng `npm install -g agent-browser && agent-browser install`. Nếu dùng tmux hoặc herdr, xem thêm các thiết lập [ở trên](#-cấu-hình).

</details>

## 🤝 Đóng góp

Rất hoan nghênh báo lỗi và pull request. Nhớ thêm một test bị rớt khi không có thay đổi của bạn.

```sh
git clone https://github.com/luukhoahoc/abnormal.nvim && cd abnormal.nvim

nvim --headless -u NONE -l tests/run.lua         # mọi test
nvim --headless -u NONE -l tests/run.lua layout  # tests/layout_spec.lua
nvim -u docs/work/abnormal/try.lua               # chạy thử mà không dùng config của bạn
```

Test cần Python 3 để chạy agent giả lập mà nó nói chuyện cùng. Lần chạy đầu sẽ tải agentic.nvim, lệnh cuối cũng cần nó.

<details>
<summary>Ghi chép thiết kế và thử nghiệm</summary>

<br>

- [Brief](docs/work/abnormal/brief.md) và [spec](docs/work/abnormal/spec.md)
- [Wireframe](docs/work/abnormal/wireframe.lua) với dữ liệu mẫu. Chạy bằng `nvim -u`
- [Cài đặt](docs/work/abnormal/evidence/install-run.md), [plugin](docs/work/abnormal/evidence/plugin-trials.md) và [khung trình duyệt](docs/work/abnormal/evidence/browser-trials.md)
- [Các agent xử lý quyền qua ACP ra sao](docs/work/abnormal/evidence/acp-probe.md)

</details>

## 💛 Cảm ơn

abnormal.nvim làm phần workspace. Nhiều việc bên trong là nhờ:

- [agentic.nvim](https://github.com/carlos-algms/agentic.nvim), phần nói chuyện với các agent
- [codediff.nvim](https://github.com/esmuellert/codediff.nvim) và [review.nvim](https://github.com/georgeguimaraes/review.nvim), cho review hai cột
- [tiny-term.nvim](https://github.com/jellydn/tiny-term.nvim), cho khung terminal
- [mini.pick](https://github.com/nvim-mini/mini.pick), cho các danh sách
- [agent-browser](https://github.com/vercel-labs/agent-browser), cho trang trong khung trình duyệt

## 📄 Giấy phép

[MIT](LICENSE)
