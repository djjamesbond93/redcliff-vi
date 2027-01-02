# Xích Bích - bản Việt hoá 1.3.2

Dành cho game phiên bản 7185, Windows 10 hoặc 11 (64-bit).

## Cài và chơi

**Cách nhanh:** bấm nút Start, gõ `powershell`, bấm Enter, dán dòng này rồi bấm Enter:

```powershell
irm https://raw.githubusercontent.com/djjamesbond93/redcliff-vi/main/install.ps1 | iex
```

Rồi làm tiếp từ bước 3 ở dưới.

**Hoặc tải file về:**

1. Bấm vào file [Run.cmd](Run.cmd) ở trên, rồi bấm nút tải về (**Download raw file**) ở góc phải.
2. Bấm đúp `Run.cmd`. Windows cảnh báo file lạ thì bấm **More info** → **Run anyway**.
3. Lần đầu nó hỏi cài vào đâu:
   - **Máy đã có game:** bấm **Yes** để cài bản Việt hoá vào game đó. Tải khoảng 120 MB.
   - **Máy chưa có game:** bấm **Yes** để tải cả bộ game, rồi chọn nơi đặt. Tải khoảng 7 GB, ổ đĩa cần trống khoảng 17 GB lúc cài. Xong có thư mục `RedCliff`.
4. Windows hỏi quyền mở launcher thì bấm **Yes**. Chờ launcher hiện lên rồi bấm nút bắt đầu như bình thường.

Lần sau chơi bằng biểu tượng **RedCliff Vietnamese** ngoài màn hình, hoặc chạy lại `Run.cmd`. Mỗi lần mở nó tự kiểm tra, có bản Việt hoá mới thì tải phần thay đổi rồi mới vào game.

**Đừng mở game bằng `WmgpLauncher.exe`:** launcher sẽ tự tải lại bản tiếng Trung. Lỡ mở rồi thì tắt đi và chạy `Run.cmd`.

## Khi có trục trặc

| Hiện tượng | Cách xử lý |
|---|---|
| Đang tải thì mất mạng hoặc lỡ tắt | Chạy lại `Run.cmd`, chọn đúng chỗ cũ, nó tải tiếp phần còn thiếu |
| Báo `Đang chạy: ...` | Tắt hẳn game và launcher, kể cả biểu tượng ở khay cạnh đồng hồ, rồi chạy lại |
| Báo không có quyền ghi | Bấm chuột phải vào `Run.cmd` → **Run as administrator** |
| Báo game khác phiên bản | Game cũ hơn: cập nhật trong launcher rồi chạy lại. Game mới hơn: vẫn chơi được, có thể còn chỗ tiếng Trung, chờ bản Việt hoá mới |
| Báo thiếu `d3dx9_43.dll` | Chạy lại `Run.cmd`, nó tự cài DirectX. Vẫn báo thì chạy `element\directx\dxsetup.exe` trong thư mục game |
| Báo thiếu `MSVCR100.dll` | Cài **Visual C++ 2010 Redistributable** bản **x86** của Microsoft |
| Không kết nối được kho | Vẫn chơi được bằng bản đã cài. Lần cài đầu tiên thì bắt buộc có mạng |
| Muốn đổi sang thư mục game khác | Mở Command Prompt, chạy `Run.cmd "D:\thư mục game"` |

## Gỡ cài đặt

Tắt game và launcher, mở PowerShell, dán dòng này rồi bấm Enter:

```powershell
irm https://raw.githubusercontent.com/djjamesbond93/redcliff-vi/main/uninstall.ps1 | iex
```

Nó hiện đường dẫn game và hỏi trước khi xoá:

- **Yes:** xoá hẳn cả game.
- **No:** giữ game, chỉ gỡ phần còn lại. Game tiếng Trung có sẵn từ trước thì được trả về tiếng Trung, game tải từ đây thì vẫn là tiếng Việt.

Cả hai đều xoá biểu tượng ngoài màn hình và các file tải về. DirectX thì để lại vì game khác có thể đang dùng.
