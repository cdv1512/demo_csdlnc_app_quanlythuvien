# Ứng dụng demo WinForms

Ứng dụng `LibraryDemo.ps1` là giao diện desktop nhỏ để trình bày tra cứu, mượn và trả sách. Nó gọi database test bằng `System.Data.SqlClient` và Windows Authentication; không chứa username/password.

## Yêu cầu

- Windows PowerShell 5.1, chạy ở chế độ STA.
- SQL Server và database Stage 2 test đã tạo bằng `Setup-Test.ps1`.
- User Windows có quyền đọc dữ liệu và execute `sp_BorrowBook`, `sp_ReturnBook`.

## Chạy

Mo PowerShell trong thu muc `DEMO_2627.ADB.CLC8`, chay `Setup-Test.ps1` neu chua tao database test, sau do chay:

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\04_AppDemo\LibraryDemo.ps1 `
    -Server 'lpc:.' `
    -Database 'LibraryPractice_Stage2_Test_Demo_20261229'
```

Server/database co the sua o dai tren cua so. Ung dung chi cho phep ten database co tien to `LibraryPractice_Stage2_Test_` va kiem tra extended property `Stage2Benchmark=isolated-v1` truoc khi chay query. Neu tao database test moi, chay `Setup-Test.ps1` truoc va nhap dung ten database moi.

Mac dinh app chay **SAFE DEMO**: giao dich muon/tra duoc rollback. Neu can trinh bay thay doi duoc luu that, hay dung database rieng co ten `LibraryPractice_Stage2_Test_LiveDemo_<suffix>` va bat co `-PersistDemoChanges`. Khong dung database benchmark hoac database nghiep vu cho che do nay. Moi thao tac ghi that se hoi xac nhan; sau khi commit, du lieu van con trong database.

Vi du tao database live demo moi (suffix phai chua duoc su dung):

```powershell
.\Setup-Test.ps1 -Server 'lpc:.' -Database 'LibraryPractice_Stage2_Test_LiveDemo_20261229'
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\04_AppDemo\LibraryDemo.ps1 `
    -Server 'lpc:.' `
    -Database 'LibraryPractice_Stage2_Test_LiveDemo_20261229' `
    -PersistDemoChanges
```

## Luồng trình bày

1. Bấm **Kiem tra ket noi**.
2. Tab **Tra cuu**: nhập ISBN và bấm **Tra cuu ban sao**; grid cho thấy tình trạng vật lý và `Available`/`On loan`.
3. Tab **Muon**: để LoanNo/MemberNo/ISBN/CopyNo mặc định, bấm **Demo muon sach**. Procedure được gọi bên trong transaction ngoài; sau khi procedure thành công, app rollback transaction demo để không làm thay đổi fixture.
4. Để minh họa lỗi mượn, chọn một CopyNo đang `On loan` trong tab tra cứu rồi nhập lại ở tab mượn. Stored procedure phải từ chối; app hiển thị lỗi SQL và dữ liệu không bị đổi.
5. Tab **Tra sach**: mặc định `OPEN-RETURN`, bấm **Xem thong tin luot** để xem tên/mã thành viên, đầu sách, bản sao, hạn trả và tình trạng hiện tại. Chọn ngày trả và `Good` hoặc `Damaged`, sau đó bấm **Demo tra sach**; ứng dụng hiển thị thông tin lượt và hỏi xác nhận trước khi gọi procedure. Trong SAFE DEMO, transaction được rollback; trong LIVE DEMO, thao tác được commit và lưu thật.
6. Nếu cần minh họa lỗi trả, nhập một LoanNo không tồn tại hoặc đã trả; app hiện lỗi thay vì báo thành công.

App bind toàn bộ đầu vào bằng SQL parameters; không nối dữ liệu người dùng vào chuỗi SQL. Stored procedure tiếp tục kiểm tra quy tắc nghiệp vụ. Thông tin thành viên hiển thị là người mượn gắn với Loan; schema demo hiện không lưu nhân viên thực hiện thao tác trả. Vùng log ghi rõ thao tác được rollback hay đã commit.

## Giới hạn

- Đây là demo desktop tối giản, không phải hệ thống production hay ứng dụng nhiều người dùng.
- SAFE DEMO rollback mọi thao tác ghi có chủ đích. LIVE DEMO commit giao dịch sau khi procedure chạy thành công; chỉ dùng database test LiveDemo riêng vì dữ liệu sẽ được lưu lại.
- Tình trạng `Available` nghĩa là bản sao không có Loan chưa trả; `CopyCondition` vẫn được hiển thị riêng.
- Script đã qua Windows PowerShell parser; backend lookup/procedure/rollback đã được smoke-test trên database test và có log trong `backend-smoke.log`. Việc mở cửa sổ và bấm từng control cần chạy trực tiếp trên desktop dùng để vấn đáp.
