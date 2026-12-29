IF DB_NAME() NOT LIKE 'LibraryPractice[_]Stage2[_]Test[_]%' OR NOT EXISTS (SELECT 1 FROM sys.extended_properties WHERE class=0 AND name=N'Stage2Benchmark' AND CONVERT(nvarchar(15),value)=N'isolated-v1') THROW 53000, 'Database is not an isolated Stage 2 test.', 1;
GO

-- Đầu sách
CREATE TABLE BookTitle (
    ISBN            VARCHAR(20) PRIMARY KEY,
    Title           NVARCHAR(200) NOT NULL,
    Publisher       NVARCHAR(150) NOT NULL,
    PublicationYear SMALLINT NOT NULL
);
GO

-- Thuộc tính đa trị: tác giả của đầu sách
CREATE TABLE BookAuthor (
    ISBN       VARCHAR(20) NOT NULL,
    AuthorName NVARCHAR(150) NOT NULL,

    PRIMARY KEY (ISBN, AuthorName),
    FOREIGN KEY (ISBN) REFERENCES BookTitle(ISBN)
);
GO

-- Bản sao sách: thực thể yếu
CREATE TABLE BookCopy (
    ISBN            VARCHAR(20) NOT NULL,
    CopyNo          INT NOT NULL,
    AcquisitionDate DATE NOT NULL,
    CopyCondition   VARCHAR(10) NOT NULL DEFAULT 'Good',

    PRIMARY KEY (ISBN, CopyNo),
    FOREIGN KEY (ISBN) REFERENCES BookTitle(ISBN),

    CHECK (CopyNo >= 1),
    CHECK (CopyCondition IN ('Good', 'Damaged', 'Lost'))
);
GO

-- Thành viên
CREATE TABLE LibraryMember (
    MemberNo    VARCHAR(20) PRIMARY KEY,
    FullName    NVARCHAR(150) NOT NULL,
    DateOfBirth DATE NOT NULL,
    Street      NVARCHAR(150),
    District    NVARCHAR(100),
    City        NVARCHAR(100)
);
GO

-- Lượt mượn sách
CREATE TABLE Loan (
    LoanNo        VARCHAR(25) PRIMARY KEY,
    MemberNo      VARCHAR(20) NOT NULL,
    ISBN          VARCHAR(20) NOT NULL,
    CopyNo        INT NOT NULL,
    BorrowingDate DATE NOT NULL,
    DueDate       DATE NOT NULL,
    ReturnDate    DATE NULL,

    FOREIGN KEY (MemberNo)
        REFERENCES LibraryMember(MemberNo),

    FOREIGN KEY (ISBN, CopyNo)
        REFERENCES BookCopy(ISBN, CopyNo),

    CHECK (DueDate > BorrowingDate),
    CHECK (
        ReturnDate IS NULL
        OR ReturnDate >= BorrowingDate
    )
);
GO

-- Mỗi bản sao chỉ có tối đa một lượt mượn chưa trả
CREATE UNIQUE INDEX UX_Loan_UnreturnedCopy
ON Loan (ISBN, CopyNo)
WHERE ReturnDate IS NULL;
GO

-- Đặt trước đầu sách
CREATE TABLE Reservation (
    MemberNo        VARCHAR(20) NOT NULL,
    ISBN            VARCHAR(20) NOT NULL,
    ReservationDate DATE NOT NULL,
    ReservationStatus VARCHAR(10) NOT NULL DEFAULT 'Waiting',

    PRIMARY KEY (MemberNo, ISBN),

    FOREIGN KEY (MemberNo)
        REFERENCES LibraryMember(MemberNo),

    FOREIGN KEY (ISBN)
        REFERENCES BookTitle(ISBN),

    CHECK (
        ReservationStatus IN ('Waiting', 'Fulfilled', 'Cancelled')
    )
);
GO