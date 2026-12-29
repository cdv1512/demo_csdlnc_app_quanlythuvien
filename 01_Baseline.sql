IF DB_NAME() NOT LIKE 'LibraryPractice[_]Stage2[_]Test[_]%' OR NOT EXISTS (
    SELECT 1 FROM sys.extended_properties
    WHERE class = 0 AND name = N'Stage2Benchmark' AND CONVERT(nvarchar(15), value) = N'isolated-v1'
) THROW 53000, 'Database is not an isolated Stage 2 test.', 1;
GO
CREATE OR ALTER PROCEDURE dbo.sp_Stage2_T1
    @ISBN varchar(20) = NULL,
    @TitlePrefix nvarchar(200) = NULL,
    @Publisher nvarchar(150) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT t.ISBN, t.Title, t.Publisher, t.PublicationYear, a.AuthorName
    FROM dbo.BookTitle AS t
    LEFT JOIN dbo.BookAuthor AS a ON a.ISBN = t.ISBN
    WHERE (@ISBN IS NULL OR t.ISBN = @ISBN)
      AND (@TitlePrefix IS NULL OR t.Title LIKE @TitlePrefix + N'%')
      AND (@Publisher IS NULL OR t.Publisher = @Publisher)
    ORDER BY t.ISBN, a.AuthorName;
END;
GO
CREATE OR ALTER PROCEDURE dbo.sp_Stage2_T2 @ISBN varchar(20)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.ISBN, t.Title, c.CopyNo, c.AcquisitionDate, c.CopyCondition,
           CASE WHEN l.LoanNo IS NULL THEN 0 ELSE 1 END AS OnLoan
    FROM dbo.BookCopy AS c
    JOIN dbo.BookTitle AS t ON t.ISBN = c.ISBN
    LEFT JOIN dbo.Loan AS l ON l.ISBN = c.ISBN AND l.CopyNo = c.CopyNo AND l.ReturnDate IS NULL
    WHERE c.ISBN = @ISBN
    ORDER BY c.CopyNo;
END;
GO
CREATE OR ALTER PROCEDURE dbo.sp_Stage2_T3
    @MemberNo varchar(20), @StartDate date, @EndDate date
AS
BEGIN
    SET NOCOUNT ON;
    SELECT l.LoanNo, l.MemberNo, l.ISBN, t.Title, l.CopyNo,
           l.BorrowingDate, l.DueDate, l.ReturnDate
    FROM dbo.Loan AS l
    JOIN dbo.BookTitle AS t ON t.ISBN = l.ISBN
    WHERE l.MemberNo = @MemberNo AND l.BorrowingDate BETWEEN @StartDate AND @EndDate
    ORDER BY l.BorrowingDate DESC, l.LoanNo DESC;
END;
GO
CREATE OR ALTER PROCEDURE dbo.sp_Stage2_T4 @StartDate date, @EndDate date
AS
BEGIN
    SET NOCOUNT ON;
    SELECT t.Publisher, COUNT(l.LoanNo) AS TotalLoans
    FROM dbo.BookTitle AS t
    LEFT JOIN dbo.Loan AS l
      ON l.ISBN = t.ISBN AND l.BorrowingDate BETWEEN @StartDate AND @EndDate
    GROUP BY t.Publisher;
END;
GO
-- T5 -> dbo.sp_BorrowBook; T6 -> dbo.sp_ReturnBook (00_Procedures.sql).
-- T7 uses separate calls for each operation. The benchmark rolls each call back.
CREATE OR ALTER PROCEDURE dbo.sp_Stage2_T7
    @Action char(1), @MemberNo varchar(20), @ISBN varchar(20), @ReservationDate date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @Action = 'I'
    BEGIN
        INSERT dbo.Reservation (MemberNo, ISBN, ReservationDate, ReservationStatus)
        VALUES (@MemberNo, @ISBN, @ReservationDate, 'Waiting');
    END
    ELSE IF @Action = 'U'
    BEGIN
        UPDATE dbo.Reservation SET ReservationStatus = 'Cancelled'
        WHERE MemberNo = @MemberNo AND ISBN = @ISBN AND ReservationStatus = 'Waiting';
        IF @@ROWCOUNT <> 1 THROW 53101, 'A waiting reservation was required.', 1;
    END
    ELSE IF @Action = 'D'
    BEGIN
        DELETE dbo.Reservation
        WHERE MemberNo = @MemberNo AND ISBN = @ISBN AND ReservationStatus = 'Cancelled';
        IF @@ROWCOUNT <> 1 THROW 53102, 'A cancelled reservation was required.', 1;
    END
    ELSE
        THROW 53103, 'Unsupported reservation action.', 1;
END;
GO
