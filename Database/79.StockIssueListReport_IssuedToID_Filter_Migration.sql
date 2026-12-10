-- ============================================================
-- Migration 79: Stock Issue List Report — Add IssuedToID Filter
--
-- Adds @IssuedToID parameter to sp_StockIssueListReport.
-- IssuedToID = 0 → All (no filter)
-- IssuedToID > 0 → filter by StockIssueDoc.IssueToID
--
-- For Branch type: IssueToID holds BranchMaster.ID
-- For Employee/Guard: IssueToID holds Employee.EMP_ID
-- ============================================================

USE [OBMSUATNEW]
GO

IF OBJECT_ID('dbo.sp_StockIssueListReport', 'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_StockIssueListReport;
GO

CREATE PROCEDURE dbo.sp_StockIssueListReport
    @WarehouseID  INT           = 0,
    @IssueToType  NVARCHAR(20)  = 'ALL',   -- ALL | Staff | Guard | Other Guards | Branch
    @IssuedToID   INT           = 0,       -- 0 = All; > 0 = specific person/branch
    @ItemID       INT           = 0,
    @FromDate     DATETIME      = NULL,
    @ToDate       DATETIME      = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @FromDate IS NULL SET @FromDate = DATEADD(DAY, -30, CAST(GETDATE() AS DATE));
    IF @ToDate   IS NULL SET @ToDate   = CAST(GETDATE() AS DATE);

    -- Extend ToDate to end of day (23:59:59)
    SET @ToDate = DATEADD(SECOND, 86399, CAST(CAST(@ToDate AS DATE) AS DATETIME));

    IF @IssueToType IS NULL OR @IssueToType = '' SET @IssueToType = 'ALL';

    SELECT
        -- Issue document header
        s.ID                                                AS IssueDocID,
        s.IssueNo,
        CONVERT(VARCHAR(20), s.IssueDate, 106)              AS IssueDate,
        s.IssueDate                                         AS IssueDateRaw,
        ISNULL(wh.Name, '')                                 AS WarehouseName,
        ISNULL(s.IssueToType, '')                           AS IssueToType,
        ISNULL(s.IssueToName, '')                           AS IssueToName,
        ISNULL(s.Remarks, '')                               AS Remarks,
        ISNULL(s.LastUpdatedBy, '')                         AS PreparedBy,

        -- Item detail
        im.ID                                               AS ItemID,
        im.Code                                             AS ItemCode,
        im.Name                                             AS ItemName,
        ISNULL(ic.Name, '')                                 AS CategoryName,
        ISNULL(bm.Name, '')                                 AS BrandName,
        ISNULL(um.Name, '')                                 AS UOMName,

        -- Quantities & cost
        ISNULL(d.IssueQty, 0)                               AS IssueQty,
        ISNULL(d.UnitCost, 0)                               AS UnitCost,
        ISNULL(d.IssueQty, 0) * ISNULL(d.UnitCost, 0)      AS LineTotal

    FROM StockIssueDoc        s
        INNER JOIN StockIssueDocDetail d   ON d.IssueDocID  = s.ID
        INNER JOIN WarehouseMaster     wh  ON s.WarehouseID = wh.ID
        INNER JOIN ItemMaster          im  ON d.ItemID      = im.ID
        LEFT  JOIN InventoryCategory   ic  ON im.CategoryID = ic.ID
        LEFT  JOIN BrandMaster         bm  ON im.BrandID    = bm.ID
        LEFT  JOIN UOMMaster           um  ON d.UOMID       = um.ID
    WHERE s.IsActive = 1
      AND s.IssueDate BETWEEN @FromDate AND @ToDate
      AND (@WarehouseID  = 0     OR s.WarehouseID = @WarehouseID)
      AND (@IssueToType  = 'ALL' OR s.IssueToType = @IssueToType)
      AND (@IssuedToID   = 0     OR s.IssueToID   = @IssuedToID)
      AND (@ItemID       = 0     OR d.ItemID       = @ItemID)
    ORDER BY
        s.IssueDate ASC,
        s.IssueNo   ASC,
        im.Name     ASC;
END
GO

PRINT 'Migration 79: sp_StockIssueListReport — @IssuedToID filter added.';
GO
