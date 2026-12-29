# Demo quan ly thu vien

Thu muc nay gom giao dien demo va cac file can thiet de tao database SQL Server test.

## Yeu cau

- Windows PowerShell va Windows Forms (chay app bang Windows PowerShell 5.1, STA).
- SQL Server 2022 tro len, compatibility level 160 de ho tro `GENERATE_SERIES`.
- `sqlcmd` trong PATH va tai khoan Windows co quyen tao database.

## Tao database test

Mo PowerShell tai thu muc nay. Dung ten database moi, vi script se dung neu database da ton tai:

```powershell
.\Setup-Test.ps1 -Server 'lpc:.' -Database 'LibraryPractice_Stage2_Test_Demo_20261229'
```

Qua trinh seed tao bo du lieu lon, co the mat vai phut. Neu ten database da ton tai, hay chon hau to moi; khong xoa hay ghi de database co san.

## Chay giao dien

Sau khi setup thanh cong, chay app voi dung server va database vua tao:

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\04_AppDemo\LibraryDemo.ps1 `
    -Server 'lpc:.' `
    -Database 'LibraryPractice_Stage2_Test_Demo_20261229'
```

Trong app:

1. Bam **Kiem tra ket noi**.
2. Tab **Tra cuu**, nhap ISBN `9780000000001`, bam **Tra cuu ban sao**.
3. Thu thao tac muon va tra voi gia tri mac dinh o cac tab tuong ung.

Moi thao tac ghi duoc rollback co chu dich de fixture test khong bi thay doi. App chi cho ket noi database co ten dung mau va co extended property test do `Setup-Test.ps1` tao; khong tu them marker vao database khac.

Xem them [huong dan giao dien](04_AppDemo/README.md).
