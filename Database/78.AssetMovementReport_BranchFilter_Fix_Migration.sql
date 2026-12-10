-- ============================================================
-- Migration 78: Asset Movement Report — Branch Filter Fix
--
-- Problem (Migration 75):
--   Transfer & Return rows used "@BranchID = 0" condition,
--   so they disappeared completely when a specific branch was chosen.
--
-- Fix:
--   Allocation : filter by BranchAllocation.BranchCode → BranchMaster.ID
--   Transfer   : filter by AssetMaster.Branch (asset's home branch code)
--                → BranchMaster.ID
--   Return     : filter via AllocationID → AssetAllocation.BranchCode
--                → BranchMaster.ID  (the original allocation's branch)
--
--   BranchID = 0  → show all three movement types (no branch filter)
--   BranchID > 0  → filter each section by their respective branch link
-- ============================================================

USE [OBMSUATNEW]
GO

IF OBJECT_ID('dbo.sp_AssetMovementReport', 'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_AssetMovementReport;
GO

CREATE PROCEDURE dbo.sp_AssetMovementReport
    @AssetID      INT          = 0,
    @MovementType NVARCHAR(20) = 'ALL',   -- ALL | ALLOCATION | TRANSFER | RETURN
    @FromDate     DATETIME     = NULL,
    @ToDate       DATETIME     = NULL,
    @BranchID     INT          = 0        -- 0 = All Branches
AS
BEGIN
    SET NOCOUNT ON;

    IF @FromDate IS NULL SET @FromDate = DATEADD(DAY, -30, CAST(GETDATE() AS DATE));
    IF @ToDate   IS NULL SET @ToDate   = CAST(GETDATE() AS DATE);
    -- include the full end day
    SET @ToDate = DATEADD(SECOND, 86399, CAST(CAST(@ToDate AS DATE) AS DATETIME));
    IF @MovementType IS NULL OR @MovementType = '' SET @MovementType = 'ALL';

    -- ── 1. Allocations ────────────────────────────────────────────────────
    -- Branch link: AssetAllocation.BranchCode → BranchMaster.Code → BranchMaster.ID
    SELECT
        'Allocation'                                            AS MovementType,
        'ALLOCATION'                                            AS MovementTypeCode,
        aa.AllocationNo                                         AS DocNo,
        CONVERT(VARCHAR(20), aa.AllocationDate, 106)            AS DocDate,
        CAST(aa.AllocationDate AS DATETIME)                     AS DocDateRaw,
        am.AssetCode,
        am.Name                                                 AS AssetName,
        ISNULL(am.AssetType,     '')                            AS AssetType,
        ISNULL(am.SerialNumber,  '')                            AS SerialNumber,
        ISNULL(am.BrandName,     '')                            AS BrandName,
        ''                                                      AS FromParty,
        ISNULL(aa.AllocatedToType, '') + ' : '
            + ISNULL(aa.AllocatedToName, '')                    AS ToParty,
        ISNULL(bm.Code, aa.BranchCode)                          AS BranchCode,
        ISNULL(bm.Name, '')                                     AS BranchName,
        am.AssetStatus                                          AS CurrentStatus,
        ISNULL(am.AssetCondition, '')                           AS AssetCondition,
        ISNULL(aa.Remarks, '')                                  AS Remarks,
        ISNULL(aa.LastUpdatedBy, '')                            AS PreparedBy,
        ISNULL(am.PurchaseAmount, 0)                            AS PurchaseValue
    FROM AssetAllocation aa
        INNER JOIN AssetMaster  am ON am.ID   = aa.AssetID
        LEFT  JOIN BranchMaster bm ON bm.Code = aa.BranchCode
    WHERE aa.IsActive = 1
      AND am.IsActive = 1
      AND CAST(aa.AllocationDate AS DATETIME) BETWEEN @FromDate AND @ToDate
      AND (@AssetID      = 0 OR aa.AssetID = @AssetID)
      AND (@MovementType IN ('ALL', 'ALLOCATION'))
      AND (@BranchID     = 0 OR bm.ID = @BranchID)

    UNION ALL

    -- ── 2. Transfers ──────────────────────────────────────────────────────
    -- Branch link: AssetMaster.Branch (asset's home branch code)
    --              → BranchMaster.Code → BranchMaster.ID
    SELECT
        'Transfer'                                              AS MovementType,
        'TRANSFER'                                              AS MovementTypeCode,
        at2.TransferNo                                          AS DocNo,
        CONVERT(VARCHAR(20), at2.TransferDate, 106)             AS DocDate,
        CAST(at2.TransferDate AS DATETIME)                      AS DocDateRaw,
        am.AssetCode,
        am.Name                                                 AS AssetName,
        ISNULL(am.AssetType,    '')                             AS AssetType,
        ISNULL(am.SerialNumber, '')                             AS SerialNumber,
        ISNULL(am.BrandName,    '')                             AS BrandName,
        ISNULL(at2.FromType, '') + ' : '
            + ISNULL(at2.FromName, '')                          AS FromParty,
        ISNULL(at2.ToType, '')   + ' : '
            + ISNULL(at2.ToName, '')                            AS ToParty,
        ISNULL(bm.Code, '')                                     AS BranchCode,
        ISNULL(bm.Name, '')                                     AS BranchName,
        am.AssetStatus                                          AS CurrentStatus,
        ISNULL(am.AssetCondition, '')                           AS AssetCondition,
        ISNULL(at2.Remarks, '')                                 AS Remarks,
        ISNULL(at2.LastUpdatedBy, '')                           AS PreparedBy,
        ISNULL(am.PurchaseAmount, 0)                            AS PurchaseValue
    FROM AssetTransfer at2
        INNER JOIN AssetMaster  am ON am.ID   = at2.AssetID
        LEFT  JOIN BranchMaster bm ON bm.Code = am.Branch
    WHERE at2.IsActive = 1
      AND am.IsActive  = 1
      AND CAST(at2.TransferDate AS DATETIME) BETWEEN @FromDate AND @ToDate
      AND (@AssetID      = 0 OR at2.AssetID = @AssetID)
      AND (@MovementType IN ('ALL', 'TRANSFER'))
      AND (@BranchID     = 0 OR bm.ID = @BranchID)

    UNION ALL

    -- ── 3. Returns ────────────────────────────────────────────────────────
    -- Branch link: AssetReturn.AllocationID → AssetAllocation.BranchCode
    --              → BranchMaster.Code → BranchMaster.ID
    SELECT
        'Return'                                                AS MovementType,
        'RETURN'                                                AS MovementTypeCode,
        ar.ReturnNo                                             AS DocNo,
        CONVERT(VARCHAR(20), ar.ReturnDate, 106)                AS DocDate,
        CAST(ar.ReturnDate AS DATETIME)                         AS DocDateRaw,
        am.AssetCode,
        am.Name                                                 AS AssetName,
        ISNULL(am.AssetType,    '')                             AS AssetType,
        ISNULL(am.SerialNumber, '')                             AS SerialNumber,
        ISNULL(am.BrandName,    '')                             AS BrandName,
        ISNULL(ar.ReturnedByType, '') + ' : '
            + ISNULL(ar.ReturnedByName, '')                     AS FromParty,
        'Pool (Returned)'                                       AS ToParty,
        ISNULL(bm.Code, '')                                     AS BranchCode,
        ISNULL(bm.Name, '')                                     AS BranchName,
        am.AssetStatus                                          AS CurrentStatus,
        ISNULL(ar.ReturnCondition, ISNULL(am.AssetCondition, ''))
                                                                AS AssetCondition,
        ISNULL(ar.Remarks, '')                                  AS Remarks,
        ISNULL(ar.LastUpdatedBy, '')                            AS PreparedBy,
        ISNULL(am.PurchaseAmount, 0)                            AS PurchaseValue
    FROM AssetReturn ar
        INNER JOIN AssetMaster    am ON am.ID          = ar.AssetID
        INNER JOIN AssetAllocation aa ON aa.ID         = ar.AllocationID
        LEFT  JOIN BranchMaster   bm ON bm.Code        = aa.BranchCode
    WHERE ar.IsActive = 1
      AND am.IsActive = 1
      AND CAST(ar.ReturnDate AS DATETIME) BETWEEN @FromDate AND @ToDate
      AND (@AssetID      = 0 OR ar.AssetID = @AssetID)
      AND (@MovementType IN ('ALL', 'RETURN'))
      AND (@BranchID     = 0 OR bm.ID = @BranchID)

    ORDER BY
        DocDateRaw       ASC,
        MovementTypeCode ASC,
        DocNo            ASC;
END
GO

PRINT 'Migration 78: sp_AssetMovementReport — Branch filter fixed for Transfer and Return rows.';
GO
