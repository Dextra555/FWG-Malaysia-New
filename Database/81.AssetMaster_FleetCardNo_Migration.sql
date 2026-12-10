-- ============================================================
-- Migration 81: Asset Master - Add FleetCardNo column
--
-- 1. Add FleetCardNo (NVARCHAR(50)) to AssetMaster table
-- 2. Update sp_Report_AssetMaster to include FleetCardNo
--
-- IDEMPOTENT: safe to re-run.
-- Target DB  : OBMSUATNEW
-- ============================================================

-- ── SECTION 1: Add FleetCardNo column to AssetMaster ──────────────────
IF NOT EXISTS (
    SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_NAME = 'AssetMaster' AND COLUMN_NAME = 'FleetCardNo'
)
BEGIN
    ALTER TABLE AssetMaster ADD FleetCardNo NVARCHAR(50) NULL;
    PRINT 'AssetMaster: FleetCardNo column added.';
END
ELSE PRINT 'AssetMaster: FleetCardNo already exists. Skipping.';
GO

-- ── SECTION 2: Update sp_Report_AssetMaster to include FleetCardNo ────
IF OBJECT_ID('dbo.sp_Report_AssetMaster', 'P') IS NOT NULL
BEGIN
    DROP PROCEDURE dbo.sp_Report_AssetMaster;
    PRINT 'sp_Report_AssetMaster: dropped for update.';
END
GO

CREATE PROCEDURE dbo.sp_Report_AssetMaster
    @AssetID INT
AS
BEGIN
    SET NOCOUNT ON;

    -- ── RS1: Asset Master detail ──────────────────────────────────────────
    SELECT
        am.ID,
        am.AssetCode,
        am.Name                                              AS AssetName,
        ISNULL(am.AssetType, '')                             AS AssetType,
        ISNULL(am.SerialNumber, '')                          AS SerialNumber,
        ISNULL(am.Description, '')                           AS Description,
        ISNULL(am.ModelNo, '')                               AS ModelNo,
        ISNULL(am.BrandName, '')                             AS BrandName,
        ISNULL(s.Name, '')                                   AS SupplierName,
        ISNULL(am.SupplierInvoiceNo, '')                     AS SupplierInvoiceNo,
        ISNULL(am.Branch, '')                                AS Branch,
        ISNULL(CAST(am.PurchaseAmount AS NVARCHAR), '')      AS PurchaseAmount,
        CONVERT(VARCHAR(20), am.PurchaseDate,       106)     AS PurchaseDate,
        CONVERT(VARCHAR(20), am.WarrantyExpiryDate, 106)     AS WarrantyExpiryDate,
        CONVERT(VARCHAR(20), am.RoadTaxRenewalDate, 106)     AS RoadTaxRenewalDate,
        CONVERT(VARCHAR(20), am.InsuranceRenewalDate,106)    AS InsuranceRenewalDate,
        am.AssetStatus,
        ISNULL(am.AssetCondition, '')                        AS AssetCondition,
        ISNULL(am.CurrentLocation, '')                       AS CurrentLocation,
        ISNULL(am.LocationStatus, '')                        AS LocationStatus,
        ISNULL(am.Remarks, '')                               AS Remarks,
        ISNULL(am.LastUpdatedBy, '')                         AS PreparedBy,
        ISNULL(am.PaymentTermType, 'FULL')                   AS PaymentTermType,
        ISNULL(am.DepositAmount, 0)                          AS DepositAmount,
        ISNULL(am.MonthlyInstallmentAmount, 0)               AS MonthlyInstallmentAmount,
        ISNULL(am.InstallmentMonths, 0)                      AS InstallmentMonths,
        CONVERT(VARCHAR(20), am.InstallmentStartDate, 106)   AS InstallmentStartDate,
        ISNULL(am.IsPreClosing, 0)                           AS IsPreClosing,
        ISNULL(am.PreClosingAmount, 0)                       AS PreClosingAmount,
        CONVERT(VARCHAR(20), am.PreClosingDate, 106)         AS PreClosingDate,
        ISNULL(am.FleetCardNo, '')                           AS FleetCardNo
    FROM  AssetMaster am
    LEFT  JOIN Suppliers s ON s.Id = am.SupplierID
    WHERE am.ID = @AssetID
      AND am.IsActive = 1;

    -- ── RS2: Installment Schedule ─────────────────────────────────────────
    SELECT
        ai.InstallmentNo                                     AS No,
        CONVERT(VARCHAR(20), ai.DueDate, 106)                AS DueDate,
        ai.Amount,
        ISNULL(ai.Status, 'Pending')                         AS Status,
        CASE WHEN ISNULL(ai.Status,'Pending') = 'Paid'
             THEN ai.Amount ELSE 0
        END                                                  AS PaidAmount,
        CASE WHEN ISNULL(ai.Status,'Pending') = 'Paid'
             THEN 0 ELSE ai.Amount
        END                                                  AS BalanceAmount
    FROM  AssetInstallment ai
    WHERE ai.AssetID  = @AssetID
      AND ai.IsActive = 1
    ORDER BY ai.InstallmentNo ASC;
END
GO

PRINT 'Migration 81: FleetCardNo added to AssetMaster and sp_Report_AssetMaster updated.';
GO
