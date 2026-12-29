param(
    [string]$Server = 'lpc:.',
    [string]$Database = 'LibraryPractice_Stage2_Test_20261227',
    [switch]$PersistDemoChanges
)

$ErrorActionPreference = 'Stop'
$script:persistDemoChanges = $PersistDemoChanges.IsPresent
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function New-TestConnection {
    param(
        [Parameter(Mandatory = $true)][string]$TargetServer,
        [Parameter(Mandatory = $true)][string]$TargetDatabase
    )

    if ($TargetDatabase -cnotmatch '^LibraryPractice_Stage2_Test_[A-Za-z0-9_]{1,45}$') {
        throw 'Chi cho phep ket noi database kiem thu co tien to LibraryPractice_Stage2_Test_.'
    }
    if ($script:persistDemoChanges -and
        $TargetDatabase -cnotmatch '^LibraryPractice_Stage2_Test_LiveDemo_[A-Za-z0-9_]{1,32}$') {
        throw 'Che do ghi that chi duoc phep tren database co ten LibraryPractice_Stage2_Test_LiveDemo_<suffix>.'
    }

    $builder = [System.Data.SqlClient.SqlConnectionStringBuilder]::new()
    $builder['Data Source'] = $TargetServer
    $builder['Initial Catalog'] = $TargetDatabase
    $builder['Integrated Security'] = $true
    $builder['Encrypt'] = $true
    $builder['TrustServerCertificate'] = $true
    $builder['Connect Timeout'] = 8

    $connection = [System.Data.SqlClient.SqlConnection]::new($builder.ConnectionString)
    try {
        $connection.Open()
        $command = $connection.CreateCommand()
        try {
            $command.CommandText = @'
IF DB_NAME() NOT LIKE 'LibraryPractice[_]Stage2[_]Test[_]%'
   OR NOT EXISTS
   (
       SELECT 1
       FROM sys.extended_properties
       WHERE class = 0
         AND name = N'Stage2Benchmark'
         AND CONVERT(nvarchar(15), value) = N'isolated-v1'
   )
    THROW 53000, 'Database is not an isolated Stage 2 test.', 1;
SELECT DB_NAME();
'@
            [void]$command.ExecuteScalar()
        }
        finally {
            $command.Dispose()
        }
        return $connection
    }
    catch {
        $connection.Dispose()
        throw
    }
}

function Add-FormLabel {
    param(
        [System.Windows.Forms.Control]$Parent,
        [string]$Text,
        [int]$X,
        [int]$Y,
        [int]$Width = 140
    )

    $label = [System.Windows.Forms.Label]::new()
    $label.Text = $Text
    $label.Location = [System.Drawing.Point]::new($X, $Y)
    $label.Size = [System.Drawing.Size]::new($Width, 24)
    $label.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $label.ForeColor = [System.Drawing.Color]::FromArgb(76, 91, 110)
    [void]$Parent.Controls.Add($label)
    return $label
}

function Set-DemoButtonStyle {
    param([System.Windows.Forms.Button]$Button)

    $Button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $Button.FlatAppearance.BorderSize = 0
    $Button.BackColor = [System.Drawing.Color]::FromArgb(37, 99, 235)
    $Button.ForeColor = [System.Drawing.Color]::White
    $Button.Font = [System.Drawing.Font]::new('Segoe UI Semibold', 9)
    $Button.Cursor = [System.Windows.Forms.Cursors]::Hand
}

function Add-TextInput {
    param(
        [System.Windows.Forms.Control]$Parent,
        [string]$Label,
        [string]$Value,
        [int]$X,
        [int]$Y,
        [int]$Width = 230
    )

    Add-FormLabel -Parent $Parent -Text $Label -X $X -Y $Y | Out-Null
    $input = [System.Windows.Forms.TextBox]::new()
    $input.Location = [System.Drawing.Point]::new($X, $Y + 25)
    $input.Size = [System.Drawing.Size]::new($Width, 25)
    $input.Text = $Value
    $input.Font = [System.Drawing.Font]::new('Segoe UI', 10)
    $input.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    [void]$Parent.Controls.Add($input)
    return $input
}

function Add-DateInput {
    param(
        [System.Windows.Forms.Control]$Parent,
        [string]$Label,
        [datetime]$Value,
        [int]$X,
        [int]$Y,
        [int]$Width = 230
    )

    Add-FormLabel -Parent $Parent -Text $Label -X $X -Y $Y | Out-Null
    $input = [System.Windows.Forms.DateTimePicker]::new()
    $input.Location = [System.Drawing.Point]::new($X, $Y + 25)
    $input.Size = [System.Drawing.Size]::new($Width, 25)
    $input.Format = [System.Windows.Forms.DateTimePickerFormat]::Custom
    $input.CustomFormat = 'yyyy-MM-dd'
    $input.Value = $Value
    $input.Font = [System.Drawing.Font]::new('Segoe UI', 10)
    [void]$Parent.Controls.Add($input)
    return $input
}

function Add-DemoParameter {
    param(
        [System.Data.SqlClient.SqlCommand]$Command,
        [string]$Name,
        [System.Data.SqlDbType]$Type,
        [int]$Size = 0,
        [Parameter(Mandatory = $true)]$Value
    )

    if ($Size -gt 0) {
        $parameter = $Command.Parameters.Add($Name, $Type, $Size)
    }
    else {
        $parameter = $Command.Parameters.Add($Name, $Type)
    }
    $parameter.Value = $Value
}

function Write-DemoLog {
    param([string]$Message)

    $timestamp = Get-Date -Format 'HH:mm:ss'
    $script:logBox.AppendText("[$timestamp] $Message`r`n")
    $script:logBox.SelectionStart = $script:logBox.TextLength
    $script:logBox.ScrollToCaret()
    $script:statusLabel.Text = $Message
    if ($Message -like 'LOI*') {
        $script:statusLabel.ForeColor = [System.Drawing.Color]::FromArgb(185, 28, 28)
    }
    elseif ($Message -match 'thanh cong|Tra cuu xong') {
        $script:statusLabel.ForeColor = [System.Drawing.Color]::FromArgb(21, 128, 61)
    }
    else {
        $script:statusLabel.ForeColor = [System.Drawing.Color]::FromArgb(76, 91, 110)
    }
}

function Invoke-BookLookup {
    $isbn = $script:lookupIsbn.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($isbn)) {
        throw 'Nhap ISBN can tra cuu.'
    }

    $connection = New-TestConnection -TargetServer $script:serverBox.Text.Trim() `
        -TargetDatabase $script:databaseBox.Text.Trim()
    try {
        $command = $connection.CreateCommand()
        try {
            $command.CommandText = @'
SELECT
    BT.ISBN,
    BT.Title,
    BT.Publisher,
    BC.CopyNo,
    BC.CopyCondition,
    CASE WHEN L.LoanNo IS NULL THEN N'Available' ELSE N'On loan' END AS Availability,
    L.LoanNo AS OpenLoanNo
FROM dbo.BookTitle AS BT
INNER JOIN dbo.BookCopy AS BC
    ON BC.ISBN = BT.ISBN
LEFT JOIN dbo.Loan AS L
    ON L.ISBN = BC.ISBN
   AND L.CopyNo = BC.CopyNo
   AND L.ReturnDate IS NULL
WHERE BT.ISBN = @ISBN
ORDER BY BC.CopyNo;
'@
            Add-DemoParameter -Command $command -Name '@ISBN' `
                -Type ([System.Data.SqlDbType]::VarChar) -Size 20 -Value $isbn
            $table = [System.Data.DataTable]::new()
            $adapter = [System.Data.SqlClient.SqlDataAdapter]::new($command)
            try {
                [void]$adapter.Fill($table)
            }
            finally {
                $adapter.Dispose()
            }
            $script:lookupGrid.DataSource = $table
            Write-DemoLog "Tra cuu xong: $($table.Rows.Count) ban sao."
            if ($table.Rows.Count -eq 0) {
                Write-DemoLog 'Khong tim thay ISBN trong database test.'
            }
        }
        finally {
            $command.Dispose()
        }
    }
    finally {
        $connection.Dispose()
    }
}

function Invoke-BorrowDemo {
    $loanNo = $script:borrowLoanNo.Text.Trim()
    $memberNo = $script:borrowMemberNo.Text.Trim()
    $isbn = $script:borrowIsbn.Text.Trim()
    $copyNo = 0
    if ([string]::IsNullOrWhiteSpace($loanNo) -or
        [string]::IsNullOrWhiteSpace($memberNo) -or
        [string]::IsNullOrWhiteSpace($isbn) -or
        -not [int]::TryParse($script:borrowCopyNo.Text, [ref]$copyNo) -or
        $copyNo -lt 1) {
        throw 'Nhap LoanNo, MemberNo, ISBN va CopyNo hop le.'
    }
    if ($script:borrowDueDate.Value.Date -le $script:borrowDate.Value.Date) {
        throw 'DueDate phai sau BorrowingDate.'
    }
    if ($script:persistDemoChanges) {
        $confirmation = [System.Windows.Forms.MessageBox]::Show(
            "Giao dich muon se duoc COMMIT va luu that tren database '$($script:databaseBox.Text.Trim())'. Tiep tuc?",
            'Xac nhan ghi giao dich muon',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        if ($confirmation -ne [System.Windows.Forms.DialogResult]::Yes) {
            Write-DemoLog "Da huy giao dich muon ($loanNo)."
            return
        }
    }

    $finishTransactionSql = if ($script:persistDemoChanges) { 'COMMIT TRANSACTION;' } else { 'ROLLBACK TRANSACTION;' }

    $connection = New-TestConnection -TargetServer $script:serverBox.Text.Trim() `
        -TargetDatabase $script:databaseBox.Text.Trim()
    try {
        $command = $connection.CreateCommand()
        try {
            $command.CommandText = @"
SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.sp_BorrowBook
        @LoanNo = @LoanNo,
        @MemberNo = @MemberNo,
        @ISBN = @ISBN,
        @CopyNo = @CopyNo,
        @BorrowingDate = @BorrowingDate,
        @DueDate = @DueDate;
    $finishTransactionSql
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
"@
            Add-DemoParameter -Command $command -Name '@LoanNo' `
                -Type ([System.Data.SqlDbType]::VarChar) -Size 25 -Value $loanNo
            Add-DemoParameter -Command $command -Name '@MemberNo' `
                -Type ([System.Data.SqlDbType]::VarChar) -Size 20 -Value $memberNo
            Add-DemoParameter -Command $command -Name '@ISBN' `
                -Type ([System.Data.SqlDbType]::VarChar) -Size 20 -Value $isbn
            Add-DemoParameter -Command $command -Name '@CopyNo' `
                -Type ([System.Data.SqlDbType]::Int) -Value $copyNo
            Add-DemoParameter -Command $command -Name '@BorrowingDate' `
                -Type ([System.Data.SqlDbType]::Date) -Value $script:borrowDate.Value.Date
            Add-DemoParameter -Command $command -Name '@DueDate' `
                -Type ([System.Data.SqlDbType]::Date) -Value $script:borrowDueDate.Value.Date
            [void]$command.ExecuteNonQuery()
            if ($script:persistDemoChanges) {
                Write-DemoLog "Muon da commit va luu that tren database ($loanNo)."
            }
            else {
                Write-DemoLog "Muon thanh cong trong transaction demo; thay doi da rollback an toan ($loanNo)."
            }
        }
        finally {
            $command.Dispose()
        }
    }
    finally {
        $connection.Dispose()
    }
}

function Get-ReturnLoanDetails {
    param([string]$LoanNo)

    $connection = New-TestConnection -TargetServer $script:serverBox.Text.Trim() `
        -TargetDatabase $script:databaseBox.Text.Trim()
    try {
        $command = $connection.CreateCommand()
        try {
            $command.CommandText = @'
SELECT
    L.LoanNo,
    L.MemberNo,
    M.FullName,
    L.ISBN,
    T.Title,
    L.CopyNo,
    L.BorrowingDate,
    L.DueDate,
    L.ReturnDate,
    C.CopyCondition
FROM dbo.Loan AS L
INNER JOIN dbo.LibraryMember AS M
    ON M.MemberNo = L.MemberNo
INNER JOIN dbo.BookTitle AS T
    ON T.ISBN = L.ISBN
INNER JOIN dbo.BookCopy AS C
    ON C.ISBN = L.ISBN
   AND C.CopyNo = L.CopyNo
WHERE L.LoanNo = @LoanNo;
'@
            Add-DemoParameter -Command $command -Name '@LoanNo' `
                -Type ([System.Data.SqlDbType]::VarChar) -Size 25 -Value $LoanNo
            $reader = $command.ExecuteReader()
            try {
                if (-not $reader.Read()) {
                    throw "Khong tim thay LoanNo '$LoanNo'."
                }

                return [pscustomobject]@{
                    LoanNo = $reader['LoanNo']
                    MemberNo = $reader['MemberNo']
                    FullName = $reader['FullName']
                    ISBN = $reader['ISBN']
                    Title = $reader['Title']
                    CopyNo = $reader['CopyNo']
                    BorrowingDate = ([datetime]$reader['BorrowingDate']).ToString('yyyy-MM-dd')
                    DueDate = ([datetime]$reader['DueDate']).ToString('yyyy-MM-dd')
                    ReturnDate = if ($reader['ReturnDate'] -is [DBNull]) { $null } else { ([datetime]$reader['ReturnDate']).ToString('yyyy-MM-dd') }
                    CopyCondition = $reader['CopyCondition']
                }
            }
            finally {
                $reader.Dispose()
            }
        }
        finally {
            $command.Dispose()
        }
    }
    finally {
        $connection.Dispose()
    }
}

function Format-ReturnLoanDetails {
    param($Details)

    $returnStatus = if ($null -eq $Details.ReturnDate) { 'Chua tra' } else { "Da tra ngay $($Details.ReturnDate)" }
    return "LoanNo: $($Details.LoanNo) | Thanh vien: $($Details.FullName) ($($Details.MemberNo))`r`nSach: $($Details.Title) | ISBN: $($Details.ISBN) | Ban sao: $($Details.CopyNo)`r`nMuon: $($Details.BorrowingDate) | Han tra: $($Details.DueDate) | Tinh trang hien tai: $($Details.CopyCondition) | $returnStatus"
}

function Invoke-ReturnDemo {
    $loanNo = $script:returnLoanNo.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($loanNo)) {
        throw 'Nhap LoanNo can tra.'
    }

    $details = Get-ReturnLoanDetails -LoanNo $loanNo
    $script:returnDetails.Text = Format-ReturnLoanDetails -Details $details
    if ($null -ne $details.ReturnDate) {
        throw "LoanNo '$loanNo' da duoc tra ngay $($details.ReturnDate)."
    }

    $persistenceNotice = if ($script:persistDemoChanges) {
        "Giao dich se duoc COMMIT va luu that tren database '$($script:databaseBox.Text.Trim())'."
    }
    else {
        'Day la transaction demo va se duoc rollback.'
    }
    $confirmation = [System.Windows.Forms.MessageBox]::Show(
        "Xac nhan tra sach cho thanh vien:`r`n`r`n$(Format-ReturnLoanDetails -Details $details)`r`n`r`nNgay tra: $($script:returnDate.Value.ToString('yyyy-MM-dd'))`r`nTinh trang sau khi tra: $($script:returnCondition.SelectedItem)`r`n`r`n$persistenceNotice",
        'Xac nhan tra sach',
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )
    if ($confirmation -ne [System.Windows.Forms.DialogResult]::Yes) {
        Write-DemoLog "Da huy demo tra sach ($loanNo)."
        return
    }

    $finishTransactionSql = if ($script:persistDemoChanges) { 'COMMIT TRANSACTION;' } else { 'ROLLBACK TRANSACTION;' }
    $connection = New-TestConnection -TargetServer $script:serverBox.Text.Trim() `
        -TargetDatabase $script:databaseBox.Text.Trim()
    try {
        $command = $connection.CreateCommand()
        try {
            $command.CommandText = @"
SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.sp_ReturnBook
        @LoanNo = @LoanNo,
        @ReturnDate = @ReturnDate,
        @CopyCondition = @CopyCondition;
    $finishTransactionSql
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
"@
            Add-DemoParameter -Command $command -Name '@LoanNo' `
                -Type ([System.Data.SqlDbType]::VarChar) -Size 25 -Value $loanNo
            Add-DemoParameter -Command $command -Name '@ReturnDate' `
                -Type ([System.Data.SqlDbType]::Date) -Value $script:returnDate.Value.Date
            Add-DemoParameter -Command $command -Name '@CopyCondition' `
                -Type ([System.Data.SqlDbType]::VarChar) -Size 10 -Value $script:returnCondition.SelectedItem
            [void]$command.ExecuteNonQuery()
            if ($script:persistDemoChanges) {
                Write-DemoLog "Tra sach da commit va luu that tren database ($loanNo)."
            }
            else {
                Write-DemoLog "Tra thanh cong trong transaction demo; thay doi da rollback an toan ($loanNo)."
            }
        }
        finally {
            $command.Dispose()
        }
    }
    finally {
        $connection.Dispose()
    }
}

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false)

$script:form = [System.Windows.Forms.Form]::new()
$script:form.Text = 'LibraryPractice - Demo quan ly thu vien'
$script:form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$script:form.Size = [System.Drawing.Size]::new(1080, 820)
$script:form.MinimumSize = [System.Drawing.Size]::new(1080, 820)
$script:form.MaximumSize = [System.Drawing.Size]::new(1080, 820)
$script:form.BackColor = [System.Drawing.Color]::FromArgb(243, 246, 251)
$script:form.Font = [System.Drawing.Font]::new('Segoe UI', 9)

$headerPanel = [System.Windows.Forms.Panel]::new()
$headerPanel.Location = [System.Drawing.Point]::new(12, 12)
$headerPanel.Size = [System.Drawing.Size]::new(1035, 64)
$headerPanel.BackColor = [System.Drawing.Color]::FromArgb(23, 45, 77)
$script:form.Controls.Add($headerPanel)

$headerTitle = [System.Windows.Forms.Label]::new()
$headerTitle.Text = 'LIBRARY PRACTICE'
$headerTitle.Location = [System.Drawing.Point]::new(18, 8)
$headerTitle.Size = [System.Drawing.Size]::new(420, 27)
$headerTitle.Font = [System.Drawing.Font]::new('Segoe UI Semibold', 15)
$headerTitle.ForeColor = [System.Drawing.Color]::White
$headerPanel.Controls.Add($headerTitle)

$headerSubtitle = [System.Windows.Forms.Label]::new()
$headerSubtitle.Text = 'Library management  |  Search, borrow and return'
$headerSubtitle.Location = [System.Drawing.Point]::new(20, 36)
$headerSubtitle.Size = [System.Drawing.Size]::new(600, 20)
$headerSubtitle.Font = [System.Drawing.Font]::new('Segoe UI', 9)
$headerSubtitle.ForeColor = [System.Drawing.Color]::FromArgb(196, 212, 235)
$headerPanel.Controls.Add($headerSubtitle)

$connectionPanel = [System.Windows.Forms.Panel]::new()
$connectionPanel.Location = [System.Drawing.Point]::new(12, 88)
$connectionPanel.Size = [System.Drawing.Size]::new(1035, 70)
$connectionPanel.BackColor = [System.Drawing.Color]::White
$connectionPanel.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
$script:form.Controls.Add($connectionPanel)

Add-FormLabel -Parent $connectionPanel -Text 'SQL SERVER' -X 12 -Y 3 -Width 120 | Out-Null
$script:serverBox = [System.Windows.Forms.TextBox]::new()
$script:serverBox.Location = [System.Drawing.Point]::new(12, 31)
$script:serverBox.Size = [System.Drawing.Size]::new(180, 25)
$script:serverBox.Text = $Server
$script:serverBox.Font = [System.Drawing.Font]::new('Segoe UI', 10)
$connectionPanel.Controls.Add($script:serverBox)

Add-FormLabel -Parent $connectionPanel -Text 'DATABASE TEST' -X 210 -Y 3 -Width 150 | Out-Null
$script:databaseBox = [System.Windows.Forms.TextBox]::new()
$script:databaseBox.Location = [System.Drawing.Point]::new(210, 31)
$script:databaseBox.Size = [System.Drawing.Size]::new(330, 25)
$script:databaseBox.Text = $Database
$script:databaseBox.Font = [System.Drawing.Font]::new('Segoe UI', 10)
$connectionPanel.Controls.Add($script:databaseBox)

$connectButton = [System.Windows.Forms.Button]::new()
$connectButton.Text = 'Kiem tra ket noi'
$connectButton.Location = [System.Drawing.Point]::new(560, 28)
$connectButton.Size = [System.Drawing.Size]::new(155, 32)
$connectButton.UseVisualStyleBackColor = $false
Set-DemoButtonStyle -Button $connectButton
$connectionPanel.Controls.Add($connectButton)

$safeModeLabel = [System.Windows.Forms.Label]::new()
$safeModeLabel.Text = if ($script:persistDemoChanges) { 'LIVE DEMO  |  writes persist' } else { 'SAFE DEMO  |  writes roll back' }
$safeModeLabel.Location = [System.Drawing.Point]::new(740, 30)
$safeModeLabel.Size = [System.Drawing.Size]::new(270, 26)
$safeModeLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
if ($script:persistDemoChanges) {
    $safeModeLabel.BackColor = [System.Drawing.Color]::FromArgb(254, 226, 226)
    $safeModeLabel.ForeColor = [System.Drawing.Color]::FromArgb(185, 28, 28)
}
else {
    $safeModeLabel.BackColor = [System.Drawing.Color]::FromArgb(220, 252, 231)
    $safeModeLabel.ForeColor = [System.Drawing.Color]::FromArgb(21, 128, 61)
}
$connectionPanel.Controls.Add($safeModeLabel)

$tabs = [System.Windows.Forms.TabControl]::new()
$tabs.Location = [System.Drawing.Point]::new(12, 170)
$tabs.Size = [System.Drawing.Size]::new(1035, 450)
$tabs.Font = [System.Drawing.Font]::new('Segoe UI Semibold', 9)
$script:form.Controls.Add($tabs)

$lookupTab = [System.Windows.Forms.TabPage]::new()
$lookupTab.Text = 'Tra cuu'
$lookupTab.BackColor = [System.Drawing.Color]::White
[void]$tabs.TabPages.Add($lookupTab)

Add-FormLabel -Parent $lookupTab -Text 'ISBN dau sach' -X 18 -Y 18 -Width 120 | Out-Null
$script:lookupIsbn = [System.Windows.Forms.TextBox]::new()
$script:lookupIsbn.Location = [System.Drawing.Point]::new(18, 45)
$script:lookupIsbn.Size = [System.Drawing.Size]::new(300, 27)
$script:lookupIsbn.Text = '9780000000001'
$script:lookupIsbn.Font = [System.Drawing.Font]::new('Segoe UI', 10)
$lookupTab.Controls.Add($script:lookupIsbn)

$lookupButton = [System.Windows.Forms.Button]::new()
$lookupButton.Text = 'Tra cuu ban sao'
$lookupButton.Location = [System.Drawing.Point]::new(340, 43)
$lookupButton.Size = [System.Drawing.Size]::new(165, 34)
$lookupButton.UseVisualStyleBackColor = $false
Set-DemoButtonStyle -Button $lookupButton
$lookupTab.Controls.Add($lookupButton)

$script:lookupGrid = [System.Windows.Forms.DataGridView]::new()
$script:lookupGrid.Location = [System.Drawing.Point]::new(18, 95)
$script:lookupGrid.Size = [System.Drawing.Size]::new(980, 305)
$script:lookupGrid.ReadOnly = $true
$script:lookupGrid.AllowUserToAddRows = $false
$script:lookupGrid.AllowUserToDeleteRows = $false
$script:lookupGrid.RowHeadersVisible = $false
$script:lookupGrid.EnableHeadersVisualStyles = $false
$script:lookupGrid.AutoSizeColumnsMode = [System.Windows.Forms.DataGridViewAutoSizeColumnsMode]::Fill
$script:lookupGrid.SelectionMode = [System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect
$script:lookupGrid.BackgroundColor = [System.Drawing.Color]::White
$script:lookupGrid.BorderStyle = [System.Windows.Forms.BorderStyle]::None
$script:lookupGrid.GridColor = [System.Drawing.Color]::FromArgb(226, 232, 240)
$script:lookupGrid.ColumnHeadersHeight = 38
$script:lookupGrid.ColumnHeadersHeightSizeMode = [System.Windows.Forms.DataGridViewColumnHeadersHeightSizeMode]::DisableResizing
$script:lookupGrid.ColumnHeadersDefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(23, 45, 77)
$script:lookupGrid.ColumnHeadersDefaultCellStyle.ForeColor = [System.Drawing.Color]::White
$script:lookupGrid.ColumnHeadersDefaultCellStyle.Font = [System.Drawing.Font]::new('Segoe UI Semibold', 9)
$script:lookupGrid.DefaultCellStyle.BackColor = [System.Drawing.Color]::White
$script:lookupGrid.DefaultCellStyle.ForeColor = [System.Drawing.Color]::FromArgb(36, 48, 65)
$script:lookupGrid.DefaultCellStyle.SelectionBackColor = [System.Drawing.Color]::FromArgb(219, 234, 254)
$script:lookupGrid.DefaultCellStyle.SelectionForeColor = [System.Drawing.Color]::FromArgb(23, 45, 77)
$script:lookupGrid.AlternatingRowsDefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(245, 248, 252)
$script:lookupGrid.RowTemplate.Height = 30
$lookupTab.Controls.Add($script:lookupGrid)

$borrowTab = [System.Windows.Forms.TabPage]::new()
$borrowTab.Text = 'Muon'
$borrowTab.BackColor = [System.Drawing.Color]::White
[void]$tabs.TabPages.Add($borrowTab)

$script:borrowLoanNo = Add-TextInput -Parent $borrowTab -Label 'LoanNo' `
    -Value ('GUI-' + (Get-Date -Format 'yyyyMMddHHmmss')) -X 20 -Y 25
$script:borrowMemberNo = Add-TextInput -Parent $borrowTab -Label 'MemberNo' `
    -Value 'M001' -X 270 -Y 25
$script:borrowIsbn = Add-TextInput -Parent $borrowTab -Label 'ISBN' `
    -Value '9780000000001' -X 520 -Y 25
$script:borrowCopyNo = Add-TextInput -Parent $borrowTab -Label 'CopyNo' `
    -Value '1' -X 770 -Y 25 -Width 180
$script:borrowDate = Add-DateInput -Parent $borrowTab -Label 'BorrowingDate' `
    -Value ([datetime]::Today) -X 20 -Y 105
$script:borrowDueDate = Add-DateInput -Parent $borrowTab -Label 'DueDate' `
    -Value ([datetime]::Today.AddDays(14)) -X 270 -Y 105

$borrowHint = [System.Windows.Forms.Label]::new()
$borrowHint.Text = 'Nut Muon se goi dbo.sp_BorrowBook trong transaction demo; thao tac duoc rollback de giu fixture.'
$borrowHint.Location = [System.Drawing.Point]::new(20, 200)
$borrowHint.Size = [System.Drawing.Size]::new(900, 45)
$borrowHint.BackColor = [System.Drawing.Color]::FromArgb(239, 246, 255)
$borrowHint.ForeColor = [System.Drawing.Color]::FromArgb(51, 65, 85)
$borrowHint.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$borrowTab.Controls.Add($borrowHint)

$borrowButton = [System.Windows.Forms.Button]::new()
$borrowButton.Text = 'Demo muon sach'
$borrowButton.Location = [System.Drawing.Point]::new(20, 270)
$borrowButton.Size = [System.Drawing.Size]::new(180, 42)
$borrowButton.UseVisualStyleBackColor = $false
Set-DemoButtonStyle -Button $borrowButton
$borrowTab.Controls.Add($borrowButton)

$returnTab = [System.Windows.Forms.TabPage]::new()
$returnTab.Text = 'Tra sach'
$returnTab.BackColor = [System.Drawing.Color]::White
[void]$tabs.TabPages.Add($returnTab)

$script:returnLoanNo = Add-TextInput -Parent $returnTab -Label 'LoanNo chua tra' `
    -Value 'OPEN-RETURN' -X 20 -Y 25 -Width 300
$returnLookupButton = [System.Windows.Forms.Button]::new()
$returnLookupButton.Text = 'Xem thong tin luot'
$returnLookupButton.Location = [System.Drawing.Point]::new(340, 43)
$returnLookupButton.Size = [System.Drawing.Size]::new(170, 34)
$returnLookupButton.UseVisualStyleBackColor = $false
Set-DemoButtonStyle -Button $returnLookupButton
$returnTab.Controls.Add($returnLookupButton)
$script:returnDate = Add-DateInput -Parent $returnTab -Label 'ReturnDate' `
    -Value ([datetime]::Today) -X 550 -Y 25 -Width 230

Add-FormLabel -Parent $returnTab -Text 'Tinh trang khi tra' -X 20 -Y 92 -Width 180 | Out-Null
$script:returnCondition = [System.Windows.Forms.ComboBox]::new()
$script:returnCondition.Location = [System.Drawing.Point]::new(20, 119)
$script:returnCondition.Size = [System.Drawing.Size]::new(230, 28)
$script:returnCondition.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$script:returnCondition.Font = [System.Drawing.Font]::new('Segoe UI', 10)
[void]$script:returnCondition.Items.Add('Good')
[void]$script:returnCondition.Items.Add('Damaged')
$script:returnCondition.SelectedIndex = 0
$returnTab.Controls.Add($script:returnCondition)

$script:returnDetails = [System.Windows.Forms.Label]::new()
$script:returnDetails.Text = 'Nhap LoanNo va bam Xem thong tin luot de xem thanh vien, sach va trang thai.'
$script:returnDetails.Location = [System.Drawing.Point]::new(20, 160)
$script:returnDetails.Size = [System.Drawing.Size]::new(980, 75)
$script:returnDetails.BackColor = [System.Drawing.Color]::FromArgb(248, 250, 252)
$script:returnDetails.ForeColor = [System.Drawing.Color]::FromArgb(51, 65, 85)
$script:returnDetails.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$returnTab.Controls.Add($script:returnDetails)

$returnHint = [System.Windows.Forms.Label]::new()
$returnHint.Text = 'Nut Demo tra sach se hien thong tin va hoi xac nhan; transaction demo rollback sau khi procedure chay thanh cong.'
$returnHint.Location = [System.Drawing.Point]::new(20, 240)
$returnHint.Size = [System.Drawing.Size]::new(900, 45)
$returnHint.BackColor = [System.Drawing.Color]::FromArgb(239, 246, 255)
$returnHint.ForeColor = [System.Drawing.Color]::FromArgb(51, 65, 85)
$returnHint.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$returnTab.Controls.Add($returnHint)

$returnButton = [System.Windows.Forms.Button]::new()
$returnButton.Text = 'Demo tra sach'
$returnButton.Location = [System.Drawing.Point]::new(20, 300)
$returnButton.Size = [System.Drawing.Size]::new(180, 42)
$returnButton.UseVisualStyleBackColor = $false
Set-DemoButtonStyle -Button $returnButton
$returnTab.Controls.Add($returnButton)

$script:statusLabel = [System.Windows.Forms.Label]::new()
$script:statusLabel.Text = 'Chua ket noi. Hay bam Kiem tra ket noi.'
$script:statusLabel.Location = [System.Drawing.Point]::new(16, 628)
$script:statusLabel.Size = [System.Drawing.Size]::new(1010, 24)
$script:statusLabel.Font = [System.Drawing.Font]::new('Segoe UI Semibold', 9)
$script:statusLabel.ForeColor = [System.Drawing.Color]::FromArgb(76, 91, 110)
$script:form.Controls.Add($script:statusLabel)

$script:logBox = [System.Windows.Forms.TextBox]::new()
$script:logBox.Location = [System.Drawing.Point]::new(16, 658)
$script:logBox.Size = [System.Drawing.Size]::new(1010, 110)
$script:logBox.Multiline = $true
$script:logBox.ReadOnly = $true
$script:logBox.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
$script:logBox.BackColor = [System.Drawing.Color]::White
$script:logBox.ForeColor = [System.Drawing.Color]::FromArgb(36, 48, 65)
$script:logBox.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
$script:logBox.Font = [System.Drawing.Font]::new('Consolas', 9)
$script:form.Controls.Add($script:logBox)

$connectButton.Add_Click({
    try {
        $connection = New-TestConnection -TargetServer $script:serverBox.Text.Trim() `
            -TargetDatabase $script:databaseBox.Text.Trim()
        $connection.Dispose()
        Write-DemoLog 'Ket noi SQL Server va database test thanh cong.'
    }
    catch {
        Write-DemoLog "LOI KET NOI: $($_.Exception.Message)"
        [System.Windows.Forms.MessageBox]::Show(
            $_.Exception.Message,
            'Khong ket noi duoc database test',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
    }
})

$lookupButton.Add_Click({
    try {
        Invoke-BookLookup
    }
    catch {
        Write-DemoLog "LOI TRA CUU: $($_.Exception.Message)"
        [System.Windows.Forms.MessageBox]::Show(
            $_.Exception.Message,
            'Tra cuu that bai',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        ) | Out-Null
    }
})

$borrowButton.Add_Click({
    try {
        Invoke-BorrowDemo
    }
    catch {
        Write-DemoLog "LOI MUON SACH: $($_.Exception.Message)"
        [System.Windows.Forms.MessageBox]::Show(
            $_.Exception.Message,
            'Muon sach that bai',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        ) | Out-Null
    }
})

$returnLookupButton.Add_Click({
    try {
        $loanNo = $script:returnLoanNo.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($loanNo)) {
            throw 'Nhap LoanNo can tra cuu.'
        }
        $details = Get-ReturnLoanDetails -LoanNo $loanNo
        $script:returnDetails.Text = Format-ReturnLoanDetails -Details $details
        Write-DemoLog "Da tra cuu luot $loanNo cho $($details.FullName) ($($details.MemberNo))."
    }
    catch {
        $script:returnDetails.Text = 'Khong lay duoc thong tin luot muon.'
        Write-DemoLog "LOI TRA CUU LUOT TRA: $($_.Exception.Message)"
        [System.Windows.Forms.MessageBox]::Show(
            $_.Exception.Message,
            'Tra cuu luot muon that bai',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        ) | Out-Null
    }
})

$returnButton.Add_Click({
    try {
        Invoke-ReturnDemo
    }
    catch {
        Write-DemoLog "LOI TRA SACH: $($_.Exception.Message)"
        [System.Windows.Forms.MessageBox]::Show(
            $_.Exception.Message,
            'Tra sach that bai',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        ) | Out-Null
    }
})

[void]$script:form.ShowDialog()
