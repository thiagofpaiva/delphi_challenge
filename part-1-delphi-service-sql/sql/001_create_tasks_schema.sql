/*
  F01 schema for the task service. This script is idempotent and applies to
  the current database. Select the target database first, for example:

    sqlcmd -S localhost -E -d delphi_challenge -i sql\001_create_tasks_schema.sql

  Data rules:
  - Title is required, non-blank and limited to 200 Unicode characters by
    NVARCHAR(200); the service also trims outer whitespace and rejects
    control characters.
  - Priority is a non-negative 32-bit integer.
  - Status is PENDING or COMPLETED.
  - CompletedAt is UTC (DATETIME2(7)) and must be set exactly when status is
    COMPLETED; it is cleared when the task returns to PENDING.
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'dbo.Tasks', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Tasks
    (
        Id          INT IDENTITY(1, 1) NOT NULL,
        Title       NVARCHAR(200) NOT NULL,
        Priority    INT NOT NULL,
        Status      VARCHAR(16) NOT NULL,
        CompletedAt DATETIME2(7) NULL,
        CONSTRAINT PK_Tasks PRIMARY KEY CLUSTERED (Id ASC),
        CONSTRAINT CK_Tasks_Title_NotBlank
            CHECK (LEN(LTRIM(RTRIM(Title))) > 0),
        CONSTRAINT CK_Tasks_Priority_Range
            CHECK (Priority >= 0),
        CONSTRAINT CK_Tasks_Status
            CHECK (Status IN ('PENDING', 'COMPLETED')),
        CONSTRAINT CK_Tasks_CompletedAt_Consistency
            CHECK (
                (Status = 'COMPLETED' AND CompletedAt IS NOT NULL)
                OR
                (Status = 'PENDING' AND CompletedAt IS NULL)
            )
    );
    PRINT N'Table dbo.Tasks created.';
END
ELSE
BEGIN
    PRINT N'Table dbo.Tasks already exists.';
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE name = N'IX_Tasks_Status_CompletedAt'
      AND object_id = OBJECT_ID(N'dbo.Tasks')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Tasks_Status_CompletedAt
        ON dbo.Tasks (Status, CompletedAt)
        INCLUDE (Priority);
    PRINT N'Index IX_Tasks_Status_CompletedAt created.';
END
ELSE
BEGIN
    PRINT N'Index IX_Tasks_Status_CompletedAt already exists.';
END;
GO
