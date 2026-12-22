/*
  Creates the dedicated application database when it does not exist.
  The default runtime configuration (TASK_DB_DATABASE) is delphi_challenge.
  If a different database name is required, change it here and set
  TASK_DB_DATABASE accordingly. Run this script with a login that can create
  databases (for example a local administrator / dbcreator).
*/
IF DB_ID(N'delphi_challenge') IS NULL
BEGIN
    CREATE DATABASE [delphi_challenge];
    PRINT N'Database [delphi_challenge] created.';
END
ELSE
BEGIN
    PRINT N'Database [delphi_challenge] already exists.';
END;
GO
