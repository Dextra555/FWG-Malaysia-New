-- ═══════════════════════════════════════════════════════════════════════════
-- Migration 68 : AssetMaster — Add PuspakomInspectionDate & SPADLicenseRenewalDate
-- Purpose      :
--   Add two new Vehicle-specific date columns to AssetMaster:
--     1. PuspakomInspectionDate   — Vehicle inspection (Puspakom) date
--     2. SPADLicenseRenewalDate   — SPAD (Suruhanjaya Pengangkutan Awam Darat)
--                                   license renewal date
--
-- Run once against OBMSUATNEW.
-- ═══════════════════════════════════════════════════════════════════════════

-- ─────────────────────────────────────────────────────────────────────────
-- SECTION 1 : Add PuspakomInspectionDate
-- ─────────────────────────────────────────────────────────────────────────
IF NOT EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS
               WHERE TABLE_NAME = 'AssetMaster'
                 AND COLUMN_NAME = 'PuspakomInspectionDate')
BEGIN
    ALTER TABLE AssetMaster ADD PuspakomInspectionDate DATE NULL;
    PRINT 'AssetMaster: PuspakomInspectionDate added.';
END
ELSE PRINT 'AssetMaster: PuspakomInspectionDate already exists.';
GO

-- ─────────────────────────────────────────────────────────────────────────
-- SECTION 2 : Add SPADLicenseRenewalDate
-- ─────────────────────────────────────────────────────────────────────────
IF NOT EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS
               WHERE TABLE_NAME = 'AssetMaster'
                 AND COLUMN_NAME = 'SPADLicenseRenewalDate')
BEGIN
    ALTER TABLE AssetMaster ADD SPADLicenseRenewalDate DATE NULL;
    PRINT 'AssetMaster: SPADLicenseRenewalDate added.';
END
ELSE PRINT 'AssetMaster: SPADLicenseRenewalDate already exists.';
GO

PRINT '============================================================';
PRINT 'Migration 68 - AssetMaster PuspakomSPAD - Completed.';
PRINT '============================================================';
GO
