-- 공개 데모용 시드 보정 — DB를 처음 만들 때(시드 01~05 다음) 한 번 실행된다.
-- reset-demo.sh가 매일 새벽 DB를 새로 만들므로, 데모는 늘 "오늘" 기준 데이터로 보인다.
USE dmart;

-- 1) 시드 날짜를 DB를 만드는 날 기준으로 옮긴다
--    시드(seed_stock_lot.sql)는 2026-09-03 발표 기준으로 만든 고정 날짜라, 그대로 두면
--    시간이 지날수록 유통기한이 지나 앱이 켜질 때 대부분 자동 폐기되고, 입고도 전부
--    오래돼 "최근 입고 속도"(포화 예상)·유통기한 색이 의미 없어진다.
--    - 입고일: 가장 늦은 입고일(2026-08-31)이 오늘이 되도록 → 최근 14일 입고가 생김
--    - 유통기한: 가장 이른 유통기한(2026-08-24)이 오늘이 되도록 → 만료된 로트 없이
--      D-3 / D-7 / D-30 / 여유가 고르게 섞임 (입고일보다 7일 더 옮기므로 입고일 > 유통기한이 되는 로트는 없음)
SET @inbound_shift = DATEDIFF(CURDATE(), '2026-08-31');
SET @expiry_shift  = DATEDIFF(CURDATE(), '2026-08-24');

UPDATE STOCK_LOT SET expiry_date  = DATE_ADD(expiry_date,  INTERVAL @expiry_shift DAY) WHERE expiry_date IS NOT NULL;
UPDATE STOCK_LOT SET inbound_date = DATE_ADD(inbound_date, INTERVAL @inbound_shift DAY);

-- 2) "유령 재고"(90일 넘게 그대로인 재고) 예시를 조금 둔다
--    유통기한이 없는 품목(공산품)의 로트 5개 중 1개만 100일 전에 들어온 것으로 —
--    창고 배치도 "유통기한 보기"에서 흐리게 보이는 블럭이 실제로 있게 하려는 것.
UPDATE STOCK_LOT SET inbound_date = DATE_SUB(inbound_date, INTERVAL 100 DAY)
 WHERE expiry_date IS NULL AND MOD(lot_id, 5) = 0;

-- 3) "데이터 초기화" 버튼의 되돌릴 기준점(SNAPSHOT_*)을 만든다
--    DataResetService.reset()은 SNAPSHOT_<테이블>이 있을 때만 되돌리는데, 기준점을 찍는
--    captureBaseline()은 화면에서 부르지 않아 새로 만든 DB에선 버튼이 아무것도 안 했다.
--    위에서 날짜를 맞춘 지금 상태를 기준점으로 둔다 (DataResetService.TABLES와 같은 5개).
DROP TABLE IF EXISTS SNAPSHOT_STOCK_LOT, SNAPSHOT_ALERT, SNAPSHOT_OUTBOUND, SNAPSHOT_RETURN_DISPOSAL, SNAPSHOT_APPROVAL;
CREATE TABLE SNAPSHOT_STOCK_LOT       AS SELECT * FROM STOCK_LOT;
CREATE TABLE SNAPSHOT_ALERT           AS SELECT * FROM ALERT;
CREATE TABLE SNAPSHOT_OUTBOUND        AS SELECT * FROM OUTBOUND;
CREATE TABLE SNAPSHOT_RETURN_DISPOSAL AS SELECT * FROM RETURN_DISPOSAL;
CREATE TABLE SNAPSHOT_APPROVAL        AS SELECT * FROM APPROVAL;
