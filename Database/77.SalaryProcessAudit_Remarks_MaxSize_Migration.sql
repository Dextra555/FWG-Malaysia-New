-- =============================================================================
-- Migration 77: SalaryProcessAudit.Remarks column size increase to VARCHAR(MAX)
-- Problem: "String or binary data would be truncated" error on Salary Processing
--          Table: FWGServerDB.dbo.SalaryProcessAudit, column: Remarks
-- Fix    : Drop default constraint → Alter column → Re-add default constraint.
-- =============================================================================

-- Step 1: Drop the default constraint if exists
DECLARE @constraintName NVARCHAR(200);

SELECT @constraintName = dc.name
FROM sys.default_constraints dc
INNER JOIN sys.columns c ON dc.parent_object_id = c.object_id
    AND dc.parent_column_id = c.column_id
INNER JOIN sys.tables t ON c.object_id = t.object_id
WHERE t.name = 'SalaryProcessAudit'
  AND c.name = 'Remarks';

IF @constraintName IS NOT NULL
BEGIN
    EXEC('ALTER TABLE [dbo].[SalaryProcessAudit] DROP CONSTRAINT [' + @constraintName + ']');
    PRINT 'Default constraint ' + @constraintName + ' dropped.';
END
ELSE
BEGIN
    PRINT 'No default constraint on SalaryProcessAudit.Remarks — skipped drop.';
END

GO

-- Step 2: Alter the column to VARCHAR(MAX)
IF EXISTS (
    SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_NAME   = 'SalaryProcessAudit'
      AND COLUMN_NAME  = 'Remarks'
      AND (DATA_TYPE  != 'varchar' OR CHARACTER_MAXIMUM_LENGTH != -1)
)
BEGIN
    ALTER TABLE [dbo].[SalaryProcessAudit]
        ALTER COLUMN [Remarks] VARCHAR(MAX) NULL;

    PRINT 'SalaryProcessAudit.Remarks altered to VARCHAR(MAX).';
END
ELSE
BEGIN
    PRINT 'SalaryProcessAudit.Remarks already VARCHAR(MAX) — skipped alter.';
END

GO

-- Step 3: Re-add default constraint with empty string
IF NOT EXISTS (
    SELECT 1 FROM sys.default_constraints dc
    INNER JOIN sys.columns c ON dc.parent_object_id = c.object_id
        AND dc.parent_column_id = c.column_id
    INNER JOIN sys.tables t ON c.object_id = t.object_id
    WHERE t.name = 'SalaryProcessAudit'
      AND c.name = 'Remarks'
)
BEGIN
    ALTER TABLE [dbo].[SalaryProcessAudit]
        ADD CONSTRAINT [DF_SalaryProcessAudit_Remarks] DEFAULT ('') FOR [Remarks];

    PRINT 'Default constraint DF_SalaryProcessAudit_Remarks re-added.';
END
ELSE
BEGIN
    PRINT 'Default constraint already exists — skipped re-add.';
END

GO
