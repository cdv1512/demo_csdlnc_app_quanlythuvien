IF DB_NAME() NOT LIKE 'LibraryPractice[_]Stage2[_]Test[_]%' OR NOT EXISTS (
    SELECT 1 FROM sys.extended_properties
    WHERE class = 0 AND name = N'Stage2Benchmark' AND CONVERT(nvarchar(15), value) = N'isolated-v1'
) THROW 53000, 'Database is not an isolated Stage 2 test.', 1;
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
IF EXISTS (SELECT 1 FROM dbo.BookTitle) THROW 53001, 'Seed requires an empty schema.', 1;

BEGIN TRANSACTION;
SELECT CONVERT(int, value) AS N,
       '978' + RIGHT('0000000000' + CONVERT(varchar(10), value), 10) AS ISBN
INTO #Titles FROM GENERATE_SERIES(1, 4000);
SELECT CONVERT(int, value) AS N,
       'M' + CASE WHEN value < 1000 THEN RIGHT('000' + CONVERT(varchar(5), value), 3)
                 ELSE CONVERT(varchar(5), value) END AS MemberNo
INTO #Members FROM GENERATE_SERIES(1, 12000);
CREATE UNIQUE CLUSTERED INDEX CX_Members ON #Members(N);
CREATE UNIQUE CLUSTERED INDEX CX_Titles ON #Titles(N);

INSERT dbo.BookTitle (ISBN, Title, Publisher, PublicationYear)
SELECT ISBN, CONCAT(N'Đầu sách ', N), CONCAT(N'NXB ', (N - 1) % 79 + 1), 1980 + N % 35
FROM #Titles;
-- A publisher whose titles have no loans, to check T4 LEFT JOIN semantics.
UPDATE dbo.BookTitle SET Publisher = N'NXB không có lượt mượn' WHERE ISBN = '9780000004000';
INSERT dbo.BookAuthor (ISBN, AuthorName)
SELECT ISBN, CONCAT(N'Tác giả ', (N * 43) % 1900 + 1) FROM #Titles
UNION ALL
SELECT ISBN, CONCAT(N'Đồng tác giả ', N % 832 + 1) FROM #Titles WHERE N % 3 = 0;
INSERT dbo.BookCopy (ISBN, CopyNo, AcquisitionDate, CopyCondition)
SELECT t.ISBN, c.value, '20140101',
       CASE WHEN t.N > 2000 AND (t.N + c.value) % 19 = 0 THEN 'Damaged'
            WHEN t.N > 2000 AND (t.N + c.value) % 41 = 0 THEN 'Lost'
            ELSE 'Good' END
FROM #Titles AS t CROSS JOIN GENERATE_SERIES(1, 4) AS c;
INSERT dbo.LibraryMember (MemberNo, FullName, DateOfBirth)
SELECT MemberNo, CONCAT(N'Thành viên ', N), DATEADD(day, N % 11000, CONVERT(date, '19650101'))
FROM #Members;

INSERT dbo.Loan (LoanNo, MemberNo, ISBN, CopyNo, BorrowingDate, DueDate, ReturnDate)
SELECT 'H' + RIGHT('000000' + CONVERT(varchar(6), g.value), 6),
       m.MemberNo, t.ISBN, c.CopyNo, d.BorrowingDate,
       DATEADD(day, 14, d.BorrowingDate), DATEADD(day, 3 + (g.value / 37) % 15, d.BorrowingDate)
FROM GENERATE_SERIES(0, 599999) AS g
CROSS APPLY (VALUES (g.value % 8000 / 4 + 1, g.value % 4 + 1, g.value / 8000)) AS c(TitleNo, CopyNo, CycleNo)
CROSS APPLY (VALUES (DATEADD(day, c.CycleNo * 56 + (g.value % 8000 * 17) % 56, CONVERT(date, '20150101')))) AS d(BorrowingDate)
JOIN #Titles AS t ON t.N = c.TitleNo
JOIN #Members AS m ON m.N = CASE WHEN g.value % 997 = 0 THEN 1
    ELSE (CONVERT(bigint, g.value) * 7919 + c.CycleNo * 2791) % 11999 + 2 END;

INSERT dbo.Loan (LoanNo, MemberNo, ISBN, CopyNo, BorrowingDate, DueDate, ReturnDate)
SELECT CONCAT('O', g.value), m.MemberNo, t.ISBN, g.value % 4 + 1, '20261201', '20261215', NULL
FROM GENERATE_SERIES(4, 2503) AS g
JOIN #Titles AS t ON t.N = g.value / 4 + 1
JOIN #Members AS m ON m.N = 11 + g.value;
INSERT dbo.Loan (LoanNo, MemberNo, ISBN, CopyNo, BorrowingDate, DueDate, ReturnDate)
VALUES ('OPEN-RETURN', 'M002', '9780000000001', 2, '20261201', '20261215', NULL),
       ('OPEN-M001-3', 'M001', '9780000000001', 3, '20261201', '20261215', NULL),
       ('OPEN-M001-4', 'M001', '9780000000001', 4, '20261201', '20261215', NULL);
INSERT dbo.Reservation (MemberNo, ISBN, ReservationDate, ReservationStatus)
SELECT m.MemberNo, t.ISBN, '20261201', CASE WHEN g.value % 4 = 0 THEN 'Cancelled' ELSE 'Waiting' END
FROM GENERATE_SERIES(1, 4000) AS g
JOIN #Members AS m ON m.N = 4000 + g.value
JOIN #Titles AS t ON t.N = (g.value * 43) % 4000 + 1;
INSERT dbo.Reservation (MemberNo, ISBN, ReservationDate, ReservationStatus)
VALUES ('M001', '9780000000001', '20261201', 'Waiting'),
       ('M003', '9780000000003', '20261201', 'Waiting'),
       ('M003', '9780000000004', '20261201', 'Cancelled');
COMMIT TRANSACTION;

UPDATE STATISTICS dbo.BookTitle WITH FULLSCAN;
UPDATE STATISTICS dbo.BookAuthor WITH FULLSCAN;
UPDATE STATISTICS dbo.BookCopy WITH FULLSCAN;
UPDATE STATISTICS dbo.LibraryMember WITH FULLSCAN;
UPDATE STATISTICS dbo.Loan WITH FULLSCAN;
UPDATE STATISTICS dbo.Reservation WITH FULLSCAN;
