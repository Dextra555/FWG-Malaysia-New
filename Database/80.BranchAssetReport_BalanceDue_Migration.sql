-- ============================================================
-- Migration 80: Branch Asset Report - Add BalanceDue column
--
-- BalanceDue logic:
--
--   FULL payment type:
--     DepositAmount entered (>0) means asset is fully paid → BalanceDue = 0
--     DepositAmount NULL/0       means not yet paid         → BalanceDue = PurchaseAmount
--
--   MONTHLY payment type:
--     BalanceDue = PurchaseAmount - SUM(Paid installments)
--
--   NULL / no PaymentTermType → treated as FULL (same rule)
--
-- IDEMPOTENT: DROP + CREATE. Safe to re-run.
-- Target DB  : OBMSUATNEW
-- ============================================================

IF OBJECT_ID('dbo.sp_BranchAssetReport', 'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_BranchAssetReport;
GO

CREATE PROCEDURE dbo.sp_BranchAssetReport
    @BranchID    INT           = 0,
    @AssetStatus NVARCHAR(30)  = 'ALL',
    @AssetType   NVARCHAR(50)  = 'ALL',
    @AssetID     INT           = 0,
    @StartDate   DATE          = NULL,
    @EndDate     DATE          = NULL
AS
BEGIN
    SET NOCOUNT ON;

    -- ── Section 1: Allocated assets (AllocatedToType = 'Branch') ─────────
    SELECT
        ISNULL(bm.Name, aa.AllocatedToName)   AS BranchName,
        ISNULL(bm.Code, aa.BranchCode)        AS BranchCode,
        aa.AllocationNo,
        CONVERT(VARCHAR(20), aa.AllocationDate, 106) AS AllocationDate,
        am.AssetCode,
        am.Name                               AS AssetName,
        ISNULL(am.AssetType, '')              AS AssetType,
        ISNULL(am.SerialNumber, '')           AS SerialNumber,
        ISNULL(am.BrandName, '')              AS BrandName,
        ISNULL(am.ModelNo, '')                AS ModelNo,
        CASE WHEN am.PurchaseDate IS NOT NULL
             THEN CONVERT(VARCHAR(20), am.PurchaseDate, 106)
             ELSE ''
        END                                   AS PurchaseDate,
        ISNULL(am.PurchaseAmount, 0)          AS PurchaseValue,
        -- BalanceDue:
        --   MONTHLY → PurchaseAmount minus sum of paid installments
        --   FULL    → DepositAmount > 0 means fully paid (0), else full amount still due
        CASE
            WHEN ISNULL(am.PaymentTermType, 'FULL') = 'MONTHLY'
            THEN ISNULL(am.PurchaseAmount, 0) -
                 ISNULL((
                     SELECT SUM(ai.Amount)
                     FROM   AssetInstallment ai
                     WHERE  ai.AssetID  = am.ID
                       AND  ai.IsActive = 1
                       AND  ai.Status   = 'Paid'
                 ), 0)
            ELSE
                -- FULL payment: DepositAmount > 0 → paid in full → 0
                CASE
                    WHEN ISNULL(am.DepositAmount, 0) > 0
                    THEN 0
                    ELSE ISNULL(am.PurchaseAmount, 0)
                END
        END                                   AS BalanceDue,
        am.AssetStatus,
        ISNULL(am.AssetCondition, '')         AS AssetCondition,
        ISNULL(am.CurrentLocation, '')        AS CurrentLocation,
        ISNULL(am.Remarks, '')                AS AssetRemarks,
        ISNULL(aa.Remarks, '')                AS AllocationRemarks,
        ISNULL(aa.LastUpdatedBy, '')          AS AllocatedBy
    FROM AssetAllocation aa
        INNER JOIN AssetMaster am ON am.ID = aa.AssetID
        LEFT  JOIN BranchMaster bm ON bm.Code = aa.BranchCode
    WHERE aa.IsActive = 1
      AND am.IsActive = 1
      AND aa.AllocatedToType = 'Branch'
      AND (@BranchID    = 0    OR bm.ID         = @BranchID)
      AND (@AssetStatus = 'ALL' OR am.AssetStatus = @AssetStatus)
      AND (@AssetType   = 'ALL' OR am.AssetType   = @AssetType)
      AND (@AssetID     = 0    OR am.ID           = @AssetID)
      AND (@StartDate   IS NULL OR aa.AllocationDate >= @StartDate)
      AND (@EndDate     IS NULL OR aa.AllocationDate <= @EndDate)

    UNION ALL

    -- ── Section 2: Unallocated assets ─────────────────────────────────────
    SELECT
        'Unallocated'                          AS BranchName,
        ''                                     AS BranchCode,
        ''                                     AS AllocationNo,
        ''                                     AS AllocationDate,
        am.AssetCode,
        am.Name                                AS AssetName,
        ISNULL(am.AssetType, '')               AS AssetType,
        ISNULL(am.SerialNumber, '')            AS SerialNumber,
        ISNULL(am.BrandName, '')               AS BrandName,
        ISNULL(am.ModelNo, '')                 AS ModelNo,
        CASE WHEN am.PurchaseDate IS NOT NULL
             THEN CONVERT(VARCHAR(20), am.PurchaseDate, 106)
             ELSE ''
        END                                    AS PurchaseDate,
        ISNULL(am.PurchaseAmount, 0)           AS PurchaseValue,
        CASE
            WHEN ISNULL(am.PaymentTermType, 'FULL') = 'MONTHLY'
            THEN ISNULL(am.PurchaseAmount, 0) -
                 ISNULL((
                     SELECT SUM(ai.Amount)
                     FROM   AssetInstallment ai
                     WHERE  ai.AssetID  = am.ID
                       AND  ai.IsActive = 1
                       AND  ai.Status   = 'Paid'
                 ), 0)
            ELSE
                CASE
                    WHEN ISNULL(am.DepositAmount, 0) > 0
                    THEN 0
                    ELSE ISNULL(am.PurchaseAmount, 0)
                END
        END                                    AS BalanceDue,
        am.AssetStatus,
        ISNULL(am.AssetCondition, '')          AS AssetCondition,
        ISNULL(am.CurrentLocation, '')         AS CurrentLocation,
        ISNULL(am.Remarks, '')                 AS AssetRemarks,
        ''                                     AS AllocationRemarks,
        ISNULL(am.LastUpdatedBy, '')           AS AllocatedBy
    FROM AssetMaster am
    WHERE am.IsActive = 1
      AND NOT EXISTS (
            SELECT 1 FROM AssetAllocation aa2
            WHERE aa2.AssetID = am.ID
              AND aa2.IsActive = 1
              AND aa2.AllocatedToType = 'Branch'
          )
      AND @BranchID   = 0
      AND (@AssetStatus = 'ALL' OR am.AssetStatus = @AssetStatus)
      AND (@AssetType   = 'ALL' OR am.AssetType   = @AssetType)
      AND (@AssetID     = 0    OR am.ID            = @AssetID)

    ORDER BY
        BranchName ASC,
        AssetType  ASC,
        AssetName  ASC;
END
GO

PRINT 'Migration 80: sp_BranchAssetReport updated with corrected BalanceDue logic.';
GO
