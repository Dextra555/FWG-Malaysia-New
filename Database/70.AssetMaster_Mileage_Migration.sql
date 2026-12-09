-- ============================================================
-- Migration 70: Add Mileage column to AssetMaster
-- Run on: OBMSUATNEW
-- Date: 2025
-- ============================================================

-- Add Mileage column (decimal, nullable) to AssetMaster
IF NOT EXISTS (
    SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_NAME = 'AssetMaster' AND COLUMN_NAME = 'Mileage'
)
BEGIN
    ALTER TABLE AssetMaster
    ADD Mileage DECIMAL(18, 2) NULL;

    PRINT 'Column Mileage added to AssetMaster.';
END
ELSE
BEGIN
    PRINT 'Column Mileage already exists in AssetMaster — skipped.';
END
GO
