-- =============================================================================
-- Migration 76: SalaryProcess.Remarks column size increase to VARCHAR(MAX)
-- Problem: "String or binary data would be truncated" error on Salary Processing
--          because repeated process log entries keep appending to Remarks column
--          and exceed the current column size limit.
-- Fix    : Drop default constraint → Alter column → Re-add default constraint.
-- =============================================================================

-- Step 1: Drop the default constraint 'DF_SalaryProcess_Remarks'
IF EXISTS (
    SELECT 1 FROM sys.default_constraints
    WHERE name = 'DF_SalaryProcess_Remarks'
)
BEGIN
    ALTER TABLE [dbo].[SalaryProcess]
        DROP CONSTRAINT [DF_SalaryProcess_Remarks];

    PRINT 'Default constraint DF_SalaryProcess_Remarks dropped.';
END
ELSE
BEGIN
    PRINT 'DF_SalaryProcess_Remarks not found — skipped drop.';
END

GO

-- Step 2: Alter the column to VARCHAR(MAX)
IF EXISTS (
    SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_NAME   = 'SalaryProcess'
      AND COLUMN_NAME  = 'Remarks'
      AND (DATA_TYPE  != 'varchar' OR CHARACTER_MAXIMUM_LENGTH != -1)
)
BEGIN
    ALTER TABLE [dbo].[SalaryProcess]
        ALTER COLUMN [Remarks] VARCHAR(MAX) NULL;

    PRINT 'SalaryProcess.Remarks altered to VARCHAR(MAX).';
END
ELSE
BEGIN
    PRINT 'SalaryProcess.Remarks already VARCHAR(MAX) — skipped alter.';
END

GO

-- Step 3: Re-add the default constraint with empty string default
IF NOT EXISTS (
    SELECT 1 FROM sys.default_constraints
    WHERE name = 'DF_SalaryProcess_Remarks'
)
BEGIN
    ALTER TABLE [dbo].[SalaryProcess]
        ADD CONSTRAINT [DF_SalaryProcess_Remarks] DEFAULT ('') FOR [Remarks];

    PRINT 'Default constraint DF_SalaryProcess_Remarks re-added.';
END
ELSE
BEGIN
    PRINT 'DF_SalaryProcess_Remarks already exists — skipped re-add.';
END

GO
