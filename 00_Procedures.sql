IF DB_NAME() NOT LIKE 'LibraryPractice[_]Stage2[_]Test[_]%' OR NOT EXISTS (SELECT 1 FROM sys.extended_properties WHERE class=0 AND name=N'Stage2Benchmark' AND CONVERT(nvarchar(15),value)=N'isolated-v1') THROW 53000, 'Database is not an isolated Stage 2 test.', 1;
GO
/* TH#2 - PROC / TRAN / FUNC / TRIGGER
   Nhóm thực hiện: 24127585, 24127386, 24127397, 24127469
   CSDL: LibraryPractice */


/* Gói của Vũ Đỗ Mạnh Hùng: thủ tục mượn sách. */

CREATE OR ALTER PROCEDURE dbo.sp_BorrowBook
    @LoanNo     VARCHAR(25),
    @MemberNo   VARCHAR(20),
    @ISBN       VARCHAR(20),
    @CopyNo     INT,
    @BorrowingDate DATE,
    @DueDate     DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NULLIF(LTRIM(RTRIM(@LoanNo)), '') IS NULL
            THROW 52001, N'Mã lượt mượn không được để trống.', 1;

        IF NULLIF(LTRIM(RTRIM(@MemberNo)), '') IS NULL
            THROW 52002, N'Mã thành viên không được để trống.', 1;

        IF NULLIF(LTRIM(RTRIM(@ISBN)), '') IS NULL OR @CopyNo IS NULL
            THROW 52003, N'Mã đầu sách và mã bản sao không hợp lệ.', 1;

        IF @BorrowingDate IS NULL OR @DueDate IS NULL
            THROW 52004, N'Ngày mượn và ngày hẹn trả không được để trống.', 1;

        IF @DueDate <= @BorrowingDate
            THROW 52005, N'Ngày hẹn trả phải sau ngày mượn.', 1;

        IF EXISTS
        (
            SELECT 1
            FROM dbo.Loan WITH (UPDLOCK, HOLDLOCK)
            WHERE LoanNo = @LoanNo
        )
            THROW 52006, N'Mã lượt mượn đã tồn tại.', 1;

        IF NOT EXISTS
        (
            SELECT 1
            FROM dbo.LibraryMember WITH (UPDLOCK, HOLDLOCK)
            WHERE MemberNo = @MemberNo
        )
            THROW 52007, N'Thành viên không tồn tại.', 1;

        IF NOT EXISTS
        (
            SELECT 1
            FROM dbo.BookTitle WITH (UPDLOCK, HOLDLOCK)
            WHERE ISBN = @ISBN
        )
            THROW 52008, N'Đầu sách không tồn tại.', 1;

        IF NOT EXISTS
        (
            SELECT 1
            FROM dbo.BookCopy WITH (UPDLOCK, HOLDLOCK)
            WHERE ISBN = @ISBN
              AND CopyNo = @CopyNo
              AND CopyCondition = 'Good'
        )
            THROW 52009, N'Bản sao không tồn tại hoặc không ở tình trạng Good.', 1;

        IF EXISTS
        (
            SELECT 1
            FROM dbo.Loan WITH (UPDLOCK, HOLDLOCK)
            WHERE ISBN = @ISBN
              AND CopyNo = @CopyNo
              AND ReturnDate IS NULL
        )
            THROW 52010, N'Bản sao đang có lượt mượn chưa trả.', 1;

        IF
        (
            SELECT COUNT_BIG(*)
            FROM dbo.Loan WITH (UPDLOCK, HOLDLOCK)
            WHERE MemberNo = @MemberNo
              AND ReturnDate IS NULL
        ) >= 5
            THROW 52011, N'Thành viên đã có tối đa 5 lượt mượn chưa trả.', 1;

        DECLARE @ReservationDate DATE;

        SELECT @ReservationDate = ReservationDate
        FROM dbo.Reservation WITH (UPDLOCK, HOLDLOCK)
        WHERE MemberNo = @MemberNo
          AND ISBN = @ISBN
          AND ReservationStatus = 'Waiting';

        IF @ReservationDate IS NOT NULL AND @BorrowingDate < @ReservationDate
            THROW 52012, N'Ngày mượn không được trước ngày đặt trước.', 1;

        INSERT INTO dbo.Loan
        (
            LoanNo, MemberNo, ISBN, CopyNo,
            BorrowingDate, DueDate, ReturnDate
        )
        VALUES
        (
            @LoanNo, @MemberNo, @ISBN, @CopyNo,
            @BorrowingDate, @DueDate, NULL
        );

        IF @ReservationDate IS NOT NULL
        BEGIN
            UPDATE dbo.Reservation
            SET ReservationStatus = 'Fulfilled'
            WHERE MemberNo = @MemberNo
              AND ISBN = @ISBN
              AND ReservationStatus = 'Waiting';

            IF @@ROWCOUNT <> 1
                THROW 52013, N'Không thể cập nhật trạng thái đặt trước.', 1;
        END;

        COMMIT TRANSACTION;
        PRINT N'Mượn sách thành công.';
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* Gói của Châu Dũng Vân: hàm tính tuổi thành viên. */

CREATE OR ALTER FUNCTION dbo.fn_CalculateMemberAge
(
    @MemberNo VARCHAR(20),
    @AsOfDate DATE
)
RETURNS INT
AS
BEGIN
    DECLARE @DateOfBirth DATE;
    DECLARE @Age INT;

    SELECT @DateOfBirth = DateOfBirth
    FROM dbo.LibraryMember
    WHERE MemberNo = @MemberNo;

    IF @DateOfBirth IS NULL
       OR @AsOfDate IS NULL
       OR @AsOfDate < @DateOfBirth
        RETURN NULL;

    SET @Age = DATEDIFF(YEAR, @DateOfBirth, @AsOfDate);

    IF DATEADD(YEAR, @Age, @DateOfBirth) > @AsOfDate
        SET @Age = @Age - 1;

    RETURN @Age;
END;
GO

/* Hiển thị tuổi của tất cả thành viên. */
SELECT
    MemberNo,
    FullName,
    dbo.fn_CalculateMemberAge(MemberNo, CAST(GETDATE() AS DATE)) AS CurrentAge
FROM dbo.LibraryMember;
GO

/* Hàm tính tiền phạt trả trễ. */

CREATE OR ALTER FUNCTION dbo.fn_CalculateLateFee
(
    @LoanNo          VARCHAR(25),
    @AsOfDate        DATE,
    @DailyFine       DECIMAL(18, 2)
)
RETURNS DECIMAL(18, 2)
AS
BEGIN
    DECLARE @BorrowingDate DATE;
    DECLARE @DueDate DATE;
    DECLARE @ReturnDate DATE;
    DECLARE @EffectiveDate DATE;
    DECLARE @LateDays INT;

    IF @DailyFine IS NULL OR @DailyFine < 0
        RETURN NULL;

    SELECT
        @BorrowingDate = BorrowingDate,
        @DueDate = DueDate,
        @ReturnDate = ReturnDate
    FROM dbo.Loan
    WHERE LoanNo = @LoanNo;

    IF @BorrowingDate IS NULL
        RETURN NULL;

    SET @EffectiveDate = COALESCE(@ReturnDate, @AsOfDate);

    IF @EffectiveDate IS NULL OR @EffectiveDate < @BorrowingDate
        RETURN NULL;

    SET @LateDays =
        CASE
            WHEN @EffectiveDate > @DueDate
                THEN DATEDIFF(DAY, @DueDate, @EffectiveDate)
            ELSE 0
        END;

    RETURN CAST(@LateDays * @DailyFine AS DECIMAL(18, 2));
END;
GO

/* Hàm tra cứu lịch sử mượn của thành viên. */

CREATE OR ALTER FUNCTION dbo.fn_MemberLoanHistory
(
    @MemberNo VARCHAR(20)
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        L.LoanNo,
        L.MemberNo,
        L.ISBN,
        BT.Title,
        L.CopyNo,
        L.BorrowingDate,
        L.DueDate,
        L.ReturnDate,
        CAST(
            CASE
                WHEN L.ReturnDate IS NULL THEN 'Unreturned'
                ELSE 'Returned'
            END AS VARCHAR(10)
        ) AS LoanStatus
    FROM dbo.Loan AS L
    INNER JOIN dbo.BookTitle AS BT
        ON BT.ISBN = L.ISBN
    WHERE L.MemberNo = @MemberNo
);
GO

/* Tra cứu lượt chưa trả theo thành viên và khoảng ngày. */
DECLARE @HistoryMemberNo VARCHAR(20) = 'MEMBER-001';
DECLARE @HistoryStartDate DATE = '2026-01-01';
DECLARE @HistoryEndDate DATE = '2026-12-31';

SELECT *
FROM dbo.fn_MemberLoanHistory(@HistoryMemberNo)
WHERE LoanStatus = 'Unreturned'
  AND BorrowingDate BETWEEN @HistoryStartDate AND @HistoryEndDate;
GO

/* Thống kê mượn sách theo nhà xuất bản. */

CREATE OR ALTER FUNCTION dbo.fn_BorrowStatisticsByPublisher
(
    @StartDate DATE,
    @EndDate DATE
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        BT.Publisher,
        COUNT(L.LoanNo) AS TotalLoans,
        COUNT(L.ReturnDate) AS ReturnedLoans,
        COUNT(L.LoanNo) - COUNT(L.ReturnDate) AS UnreturnedLoans,
        CAST(
            CASE
                WHEN COUNT(L.LoanNo) = 0 THEN 0.0
                ELSE 100.0 * COUNT(L.ReturnDate) / COUNT(L.LoanNo)
            END AS DECIMAL(6, 2)
        ) AS ReturnPercentage
    FROM dbo.BookTitle AS BT
    LEFT JOIN dbo.Loan AS L
        ON L.ISBN = BT.ISBN
       AND L.BorrowingDate >= @StartDate
       AND L.BorrowingDate <= @EndDate
    WHERE @StartDate IS NOT NULL
      AND @EndDate IS NOT NULL
      AND @StartDate <= @EndDate
    GROUP BY BT.Publisher
);
GO

/* Trigger giới hạn 5 lượt mượn chưa trả mỗi thành viên. */

CREATE OR ALTER TRIGGER dbo.trg_Loan_Max5Unreturned
ON dbo.Loan
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS
    (
        SELECT 1
        FROM dbo.Loan AS L
        INNER JOIN
        (
            SELECT DISTINCT MemberNo
            FROM inserted
        ) AS I
            ON I.MemberNo = L.MemberNo
        WHERE L.ReturnDate IS NULL
        GROUP BY L.MemberNo
        HAVING COUNT(*) > 5
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 51001, N'Mỗi thành viên chỉ được có tối đa 5 lượt mượn chưa trả.', 1;
    END;
END;
GO

/* Trigger kiểm tra Reservation Fulfilled có lượt mượn hợp lệ. */

CREATE OR ALTER TRIGGER dbo.trg_Reservation_FulfilledHasLoan
ON dbo.Reservation
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS
    (
        SELECT 1
        FROM inserted AS R
        WHERE R.ReservationStatus = 'Fulfilled'
          AND NOT EXISTS
          (
              SELECT 1
              FROM dbo.Loan AS L
              WHERE L.MemberNo = R.MemberNo
                AND L.ISBN = R.ISBN
                AND L.BorrowingDate >= R.ReservationDate
          )
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 51002, N'Đặt trước Fulfilled phải có lượt mượn hợp lệ.', 1;
    END;
END;
GO

/* Gói của Lê Huy: thủ tục trả sách. */

CREATE OR ALTER PROCEDURE dbo.sp_ReturnBook
    @LoanNo        VARCHAR(25),
    @ReturnDate    DATE,
    @CopyCondition VARCHAR(10)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @ISBN VARCHAR(20);
        DECLARE @CopyNo INT;
        DECLARE @BorrowingDate DATE;
        DECLARE @ExistingReturnDate DATE;

        SELECT
            @ISBN = ISBN,
            @CopyNo = CopyNo,
            @BorrowingDate = BorrowingDate,
            @ExistingReturnDate = ReturnDate
        FROM dbo.Loan WITH (UPDLOCK, HOLDLOCK)
        WHERE LoanNo = @LoanNo;

        IF @ISBN IS NULL
            THROW 50011, N'Lượt mượn không tồn tại.', 1;

        IF @ExistingReturnDate IS NOT NULL
            THROW 50012, N'Lượt mượn này đã được trả.', 1;

        IF @ReturnDate IS NULL OR @ReturnDate < @BorrowingDate
            THROW 50013, N'Ngày trả không hợp lệ.', 1;

        IF @CopyCondition IS NULL
           OR @CopyCondition NOT IN ('Good', 'Damaged')
            THROW 50014, N'Tình trạng sau khi trả chỉ được là Good hoặc Damaged.', 1;

        UPDATE dbo.Loan
        SET ReturnDate = @ReturnDate
        WHERE LoanNo = @LoanNo
          AND ReturnDate IS NULL;

        IF @@ROWCOUNT <> 1
            THROW 50015, N'Cập nhật ngày trả thất bại.', 1;

        UPDATE dbo.BookCopy
        SET CopyCondition = @CopyCondition
        WHERE ISBN = @ISBN
          AND CopyNo = @CopyNo;

        IF @@ROWCOUNT <> 1
            THROW 50016, N'Cập nhật tình trạng bản sao thất bại.', 1;

        COMMIT TRANSACTION;
        PRINT N'Trả sách thành công.';
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

