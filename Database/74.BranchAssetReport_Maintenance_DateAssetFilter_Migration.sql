-- ============================================================
-- Migration 74: Update sp_BranchAssetReport
--
-- Asset Maintenance mode: Add date range filter (@StartDate,
-- @EndDate) and asset-specific filter (@AssetID).
--
-- @StartDate / @EndDate  → filter mnt.StartDate range
--                          NULL = no date filter (all records)
-- @AssetID               → 0 = All Assets, >0 = specific asset
--
-- IDEMPOTENT: DROP + CREATE. Safe to re-run.   5
-- Target DB  : OBMSUATNEW (UAT) / FWGServerDB (Live)
-- ============================================================

PRINT 'Migration 74: Updating sp_BranchAssetReport (Maintenance date+asset filter)...';

IF OBJECT_ID('dbo.sp_BranchAssetReport', 'P') IS NOT NULL
BEGIN
    DROP PROCEDURE dbo.sp_BranchAssetReport;
    PRINT 'sp_BranchAssetReport: dropped existing.';
END
GO

CREATE PROCEDURE dbo.sp_BranchAssetReport
    @BranchID    INT           = 0,
    @AssetStatus NVARCHAR(30)  = 'ALL',
    @AssetType   NVARCHAR(50)  = 'ALL',
    @AssetID     INT           = 0,         -- 0 = All Assets (maintenance only)
    @StartDate   DATE          = NULL,       -- NULL = no date filter
    @EndDate     DATE          = NULL
AS
BEGIN
    SET NOCOUNT ON;

    -- ════════════════════════════════════════════════════════════════════════
    -- SPECIAL MODE: Asset Maintenance
    -- Filters: Branch, Status, Asset (item), Date range (StartDate)
    -- ════════════════════════════════════════════════════════════════════════
    IF @AssetType = 'Asset Maintenance'
    BEGIN
        SELECT
            ISNULL(bm.Name, ISNULL(mnt.BranchName, 'Unallocated'))  AS BranchName,
            am.AssetCode,
            am.Name                                                   AS AssetName,
            ISNULL(am.SerialNumber, '')                               AS SerialNumber,
            ISNULL(am.AssetType, '')                                  AS AssetType,
            mnt.MaintenanceNo,
            mnt.MaintenanceType,
            CONVERT(VARCHAR(20), mnt.StartDate, 106)                  AS StartDate,
            CASE WHEN mnt.CompletionDate IS NOT NULL
                 THEN CONVERT(VARCHAR(20), mnt.CompletionDate, 106)
                 ELSE '' END                                          AS CompletionDate,
            mnt.Status                                                AS MaintenanceStatus,
            ISNULL(mnt.VendorName, '')                                AS VendorName,
            ISNULL(mnt.MaintenanceCost, 0)                            AS MaintenanceCost,
            ISNULL(mnt.ProblemDescription, '')                        AS ProblemDescription,
            ISNULL(mnt.Remarks, '')                                   AS Remarks,
            ISNULL(mnt.LastUpdatedBy, '')                             AS LastUpdatedBy
        FROM  AssetMaintenance mnt
        INNER JOIN AssetMaster am ON am.ID = mnt.AssetID
        LEFT JOIN (
            SELECT aa2.AssetID, bm2.Name AS BranchName,
                   ROW_NUMBER() OVER (PARTITION BY aa2.AssetID ORDER BY aa2.ID DESC) AS rn
            FROM AssetAllocation aa2
            INNER JOIN BranchMaster bm2 ON bm2.Code = aa2.BranchCode
            WHERE aa2.IsActive = 1
              AND aa2.AllocatedToType = 'Branch'
        ) alloc ON alloc.AssetID = am.ID AND alloc.rn = 1
        LEFT JOIN BranchMaster bm ON bm.Name = alloc.BranchName
        WHERE mnt.IsActive = 1
          AND am.IsActive  = 1
          AND (@AssetStatus = 'ALL' OR mnt.Status = @AssetStatus)
          AND (@BranchID   = 0     OR bm.ID       = @BranchID)
          AND (@AssetID    = 0     OR am.ID        = @AssetID)
          AND (@StartDate  IS NULL OR CAST(mnt.StartDate AS DATE) >= @StartDate)
          AND (@EndDate    IS NULL OR CAST(mnt.StartDate AS DATE) <= @EndDate)
        ORDER BY
            ISNULL(bm.Name, ISNULL(mnt.BranchName, 'Unallocated')),
            am.Name,
            mnt.StartDate DESC;
        RETURN;
    END

    -- ════════════════════════════════════════════════════════════════════════
    -- SPECIAL MODE: Asset Due List
    -- (Puspakom, SPAD, SerialNo added in Migration 73)
    -- ════════════════════════════════════════════════════════════════════════
    IF @AssetType = 'Asset Due List'
    BEGIN
        SELECT
            ISNULL(alloc.BranchName, 'Unallocated')          AS BranchName,
            am.AssetCode,
            am.Name                                           AS AssetName,
            ISNULL(am.SerialNumber, '')                       AS SerialNumber,
            ISNULL(am.AssetType, '')                          AS AssetType,
            am.AssetStatus,
            ISNULL(am.Branch, '')                             AS Branch,
            -- Road Tax
            CASE WHEN am.RoadTaxRenewalDate IS NOT NULL
                 THEN CONVERT(VARCHAR(20), am.RoadTaxRenewalDate, 106)
                 ELSE '' END                                  AS RoadTaxRenewalDate,
            CASE WHEN am.RoadTaxRenewalDate IS NOT NULL
                 THEN DATEDIFF(DAY, CAST(GETDATE() AS DATE), CAST(am.RoadTaxRenewalDate AS DATE))
                 ELSE NULL END                                AS RoadTaxDaysLeft,
            -- Insurance
            CASE WHEN am.InsuranceRenewalDate IS NOT NULL
                 THEN CONVERT(VARCHAR(20), am.InsuranceRenewalDate, 106)
                 ELSE '' END                                  AS InsuranceRenewalDate,
            CASE WHEN am.InsuranceRenewalDate IS NOT NULL
                 THEN DATEDIFF(DAY, CAST(GETDATE() AS DATE), CAST(am.InsuranceRenewalDate AS DATE))
                 ELSE NULL END                                AS InsuranceDaysLeft,
            -- Service
            CASE WHEN am.ServiceLastDate IS NOT NULL
                 THEN CONVERT(VARCHAR(20), DATEADD(MONTH, 3, am.ServiceLastDate), 106)
                 ELSE '' END                                  AS ServiceDueDate,
            CASE WHEN am.ServiceLastDate IS NOT NULL
                 THEN DATEDIFF(DAY, CAST(GETDATE() AS DATE), CAST(DATEADD(MONTH, 3, am.ServiceLastDate) AS DATE))
                 ELSE NULL END                                AS ServiceDaysLeft,
            -- Warranty
            CASE WHEN am.WarrantyExpiryDate IS NOT NULL
                 THEN CONVERT(VARCHAR(20), am.WarrantyExpiryDate, 106)
                 ELSE '' END                                  AS WarrantyExpiryDate,
            CASE WHEN am.WarrantyExpiryDate IS NOT NULL
                 THEN DATEDIFF(DAY, CAST(GETDATE() AS DATE), CAST(am.WarrantyExpiryDate AS DATE))
                 ELSE NULL END                                AS WarrantyDaysLeft,
            -- Puspakom
            CASE WHEN am.PuspakomInspectionDate IS NOT NULL
                 THEN CONVERT(VARCHAR(20), am.PuspakomInspectionDate, 106)
                 ELSE '' END                                  AS PuspakomInspectionDate,
            CASE WHEN am.PuspakomInspectionDate IS NOT NULL
                 THEN DATEDIFF(DAY, CAST(GETDATE() AS DATE), CAST(am.PuspakomInspectionDate AS DATE))
                 ELSE NULL END                                AS PuspakomDaysLeft,
            -- SPAD
            CASE WHEN am.SPADLicenseRenewalDate IS NOT NULL
                 THEN CONVERT(VARCHAR(20), am.SPADLicenseRenewalDate, 106)
                 ELSE '' END                                  AS SPADLicenseRenewalDate,
            CASE WHEN am.SPADLicenseRenewalDate IS NOT NULL
                 THEN DATEDIFF(DAY, CAST(GETDATE() AS DATE), CAST(am.SPADLicenseRenewalDate AS DATE))
                 ELSE NULL END                                AS SPADDaysLeft
        FROM AssetMaster am
        LEFT JOIN (
            SELECT aa2.AssetID, bm2.Name AS BranchName,
                   ROW_NUMBER() OVER (PARTITION BY aa2.AssetID ORDER BY aa2.ID DESC) AS rn
            FROM AssetAllocation aa2
            INNER JOIN BranchMaster bm2 ON bm2.Code = aa2.BranchCode
            WHERE aa2.IsActive = 1 AND aa2.AllocatedToType = 'Branch'
        ) alloc ON alloc.AssetID = am.ID AND alloc.rn = 1
        LEFT JOIN BranchMaster bm ON bm.Name = alloc.BranchName
        WHERE am.IsActive = 1
          AND (@BranchID = 0 OR bm.ID = @BranchID)
          AND (
                am.RoadTaxRenewalDate       IS NOT NULL OR
                am.InsuranceRenewalDate     IS NOT NULL OR
                am.ServiceLastDate          IS NOT NULL OR
                am.WarrantyExpiryDate       IS NOT NULL OR
                am.PuspakomInspectionDate   IS NOT NULL OR
                am.SPADLicenseRenewalDate   IS NOT NULL
              )
        ORDER BY
            ISNULL(alloc.BranchName, 'Unallocated'),
            am.Name;
        RETURN;
    END

    -- ════════════════════════════════════════════════════════════════════════
    -- NORMAL MODE: Asset Allocation
    -- ════════════════════════════════════════════════════════════════════════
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
             ELSE '' END                      AS PurchaseDate,
        ISNULL(am.PurchaseAmount, 0)          AS PurchaseValue,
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
      AND (@BranchID    = 0 OR bm.ID = @BranchID)
      AND (@AssetStatus = 'ALL' OR am.AssetStatus = @AssetStatus)
      AND (@AssetType   = 'ALL' OR am.AssetType   = @AssetType)

    UNION ALL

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
             ELSE '' END                       AS PurchaseDate,
        ISNULL(am.PurchaseAmount, 0)           AS PurchaseValue,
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

    ORDER BY BranchName ASC, AssetType ASC, AssetName ASC;
END
GO

PRINT 'Migration 74: sp_BranchAssetReport updated with Maintenance date+asset filters.';
GO
