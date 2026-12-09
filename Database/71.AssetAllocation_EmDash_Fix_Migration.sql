-- =============================================================================
-- Migration 71: Fix em dash (—) in AssetAllocations.AllocatedToName
-- -----------------------------------------------------------------------------
-- Problem : Old allocation records stored branch name as "FWG002-PCH — PCH"
--           (em dash U+2014). Live server shows this as "â€"" due to charset
--           mismatch when the browser reads the JSON response.
-- Fix     : Replace em dash (—) with " - " (space-hyphen-space) in
--           AssetAllocations.AllocatedToName and AssetMovementHistory columns.
-- Safe    : UPDATE only affects rows that actually contain the em dash.
--           No schema change, no data loss.
-- Run on  : OBMSUATNEW (UAT) and FWGServerDB (Live) — both need this fix.
-- =============================================================================

-- Step 1: Fix AssetAllocation table
UPDATE AssetAllocation
SET AllocatedToName = REPLACE(AllocatedToName, NCHAR(8212), ' - ')
WHERE AllocatedToName LIKE N'%' + NCHAR(8212) + N'%';

-- Step 2: Fix AssetMovementHistory table (FromLocation / ToLocation columns)
UPDATE AssetMovementHistory
SET FromLocation = REPLACE(FromLocation, NCHAR(8212), ' - ')
WHERE FromLocation LIKE N'%' + NCHAR(8212) + N'%';

UPDATE AssetMovementHistory
SET ToLocation = REPLACE(ToLocation, NCHAR(8212), ' - ')
WHERE ToLocation LIKE N'%' + NCHAR(8212) + N'%';

-- Step 3: Verify — should return 0 rows after fix
SELECT 'AssetAllocation remaining' AS TableName, COUNT(*) AS Cnt
FROM AssetAllocation
WHERE AllocatedToName LIKE N'%' + NCHAR(8212) + N'%'
UNION ALL
SELECT 'AssetMovementHistory FromLocation', COUNT(*)
FROM AssetMovementHistory
WHERE FromLocation LIKE N'%' + NCHAR(8212) + N'%'
UNION ALL
SELECT 'AssetMovementHistory ToLocation', COUNT(*)
FROM AssetMovementHistory
WHERE ToLocation LIKE N'%' + NCHAR(8212) + N'%';
