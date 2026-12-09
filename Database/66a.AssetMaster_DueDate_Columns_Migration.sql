-- ============================================================
-- Migration 66a: AssetMaster — Add Due Date Columns
--
-- These columns are required by sp_BranchAssetReport
-- (Asset Due List mode — Migration 66).
--
-- Live DB already had these columns.
-- UAT DB (OBMSUATNEW) was missing RoadTaxRenewalDate,
-- InsuranceRenewalDate, and WarrantyExpiryDate.
-- ServiceLastDate was already present in UAT.
--
-- IDEMPOTENT: IF NOT EXISTS check. Safe to re-run.
-- Target DB  : OBMSUATNEW (UAT) / FWGServerDB (Live)
-- ============================================================

PRINT 'Migration 66a: Adding Due Date columns to AssetMaster...';

IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('AssetMaster') AND name = 'RoadTaxRenewalDate')
BEGIN
    ALTER TABLE AssetMaster ADD RoadTaxRenewalDate DATE NULL;
    PRINT 'AssetMaster: RoadTaxRenewalDate added.';
END
ELSE
    PRINT 'AssetMaster: RoadTaxRenewalDate already exists — skipped.';

IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('AssetMaster') AND name = 'InsuranceRenewalDate')
BEGIN
    ALTER TABLE AssetMaster ADD InsuranceRenewalDate DATE NULL;
    PRINT 'AssetMaster: InsuranceRenewalDate added.';
END
ELSE
    PRINT 'AssetMaster: InsuranceRenewalDate already exists — skipped.';

IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('AssetMaster') AND name = 'ServiceLastDate')
BEGIN
    ALTER TABLE AssetMaster ADD ServiceLastDate DATE NULL;
    PRINT 'AssetMaster: ServiceLastDate added.';
END
ELSE
    PRINT 'AssetMaster: ServiceLastDate already exists — skipped.';

IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('AssetMaster') AND name = 'WarrantyExpiryDate')
BEGIN
    ALTER TABLE AssetMaster ADD WarrantyExpiryDate DATE NULL;
    PRINT 'AssetMaster: WarrantyExpiryDate added.';
END
ELSE
    PRINT 'AssetMaster: WarrantyExpiryDate already exists — skipped.';

PRINT 'Migration 66a: Done.';
