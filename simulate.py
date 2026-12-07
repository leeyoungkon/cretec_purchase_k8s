"""크레텍 구매 실습. 1 tick = 1 영업일, 1 트랜잭션."""
import argparse
from collections import defaultdict
from datetime import timedelta
from getpass import getpass
import math
import os
import random
import time

import pymysql
from pymysql.cursors import DictCursor


def business_days(day, count):
    while count:
        day += timedelta(days=1)
        if day.weekday() < 5:
            count -= 1
    return day


def poisson(mean, rng):
    # 작은 평균의 일별 독립 수요를 생성한다.
    cutoff = math.exp(-mean)
    product = 1.0
    count = 0
    while product > cutoff:
        product *= rng.random()
        count += 1
    return max(0, count - 1)


def receive(cur, day):
    cur.execute("""SELECT l.line_id,l.item_id,v.outstanding
                   FROM purchase_order_line l JOIN v_purchase v ON l.line_id=v.line_id
                   WHERE l.scheduled_arrival=%s AND v.outstanding>0""", (day,))
    receipts = defaultdict(int)
    for row in cur.fetchall():
        qty = int(row['outstanding'])
        cur.execute("INSERT INTO goods_receipt(line_id,receipt_date,qty) VALUES(%s,%s,%s)",
                    (row['line_id'], day, qty))
        receipts[row['item_id']] += qty
    return receipts


def simulate_day(cur, policy):
    cur.execute("SELECT * FROM sim_state WHERE id=1 FOR UPDATE")
    state = cur.fetchone()
    if not state:
        raise RuntimeError("먼저 02_seed.sql을 실행하세요.")
    day = state['next_day']
    receipts = receive(cur, day)
    cur.execute("SELECT item_id,SUM(outstanding) AS qty FROM v_purchase GROUP BY item_id")
    pending = {r['item_id']: int(r['qty']) for r in cur.fetchall()}
    cur.execute("""SELECT i.*,s.lead_days FROM item i JOIN supplier s USING(supplier_id)
                   ORDER BY i.item_id""")
    orders = {}
    lost_total = 0
    for item in cur.fetchall():
        sku, supplier = item['item_id'], item['supplier_id']
        # 정책을 바꾸어도 같은 날짜·품목의 수요와 공급사 지연 조건은 동일하다.
        seed = f"{state['rng_seed']}:{day}:"
        mean = item['mean_demand']
        if sku == 'T17' and 31 <= state['day_no'] <= 35:
            mean *= 2
        demand = poisson(mean, random.Random(seed + sku))
        opening = item['on_hand']
        available = opening + receipts[sku]
        sold = min(available, demand)
        closing = available - sold
        lost = demand - sold
        lost_total += lost
        cur.execute("INSERT INTO daily_sales VALUES(%s,%s,%s,%s,%s)",
                    (day, sku, demand, sold, lost))
        outstanding = pending.get(sku, 0)
        position = closing + outstanding
        threshold = item['safety_stock']
        if policy == 'reorder':
            threshold += item['mean_demand'] * item['lead_days']
        if position <= threshold:
            lot = item['lot_size']
            target = max(item['target_stock'], threshold + lot)
            qty = ((target - position + lot - 1) // lot) * lot
            if supplier not in orders:
                cur.execute("INSERT INTO purchase_order(supplier_id,order_date) VALUES(%s,%s)",
                            (supplier, day))
                orders[supplier] = cur.lastrowid
            expected = business_days(day, item['lead_days'])
            delay = 2 if random.Random(seed + supplier).random() < 0.15 else 0
            arrival = business_days(expected, delay)
            cur.execute("""INSERT INTO purchase_order_line
                        (order_id,item_id,qty,unit_price,expected_date,scheduled_arrival,
                         position_at_order,threshold_qty) VALUES(%s,%s,%s,%s,%s,%s,%s,%s)""",
                        (orders[supplier], sku, qty, item['unit_price'], expected, arrival,
                         position, threshold))
            outstanding += qty
        cur.execute("UPDATE item SET on_hand=%s WHERE item_id=%s", (closing, sku))
        cur.execute("INSERT INTO daily_inventory VALUES(%s,%s,%s,%s,%s,%s,%s)",
                    (day, sku, opening, receipts[sku], sold, closing, outstanding))
    cur.execute("UPDATE sim_state SET next_day=%s,day_no=day_no+1 WHERE id=1",
                (business_days(day, 1),))
    return day, len(orders), sum(receipts.values()), lost_total


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--days', type=int, help='이번 실행에서 처리할 영업일 수')
    parser.add_argument('--interval', type=float, default=10, help='하루당 실제 초')
    parser.add_argument('--policy', choices=['safety', 'reorder'], default='safety')
    args = parser.parse_args()
    if args.interval < 0 or not math.isfinite(args.interval) or (args.days is not None and args.days < 1):
        parser.error('interval은 0 이상의 유한수, days는 양수여야 합니다.')
    password = os.getenv('DB_PASSWORD')
    db = pymysql.connect(host=os.getenv('DB_HOST', '127.0.0.1'),
                         port=int(os.getenv('DB_PORT', '3306')),
                         user=os.getenv('DB_USER', 'root'),
                         password=password if password is not None else getpass('MySQL password: '),
                         database=os.getenv('DB_NAME', 'cretec_sim'),
                         charset='utf8mb4', cursorclass=DictCursor, autocommit=False)
    try:
        completed = 0
        while args.days is None or completed < args.days:
            start = time.monotonic()
            with db.cursor() as cur:
                day, orders, received, lost = simulate_day(cur, args.policy)
            db.commit()
            completed += 1
            print(f'{day} | 발주서 {orders}건 | 입고수량 {received} | 미충족수량 {lost}', flush=True)
            if completed != args.days:
                time.sleep(max(0, args.interval - (time.monotonic() - start)))
    except KeyboardInterrupt:
        db.rollback()
        print('중단했습니다. 다음 실행은 마지막 커밋 이후부터 진행합니다.')
    finally:
        db.close()


if __name__ == '__main__':
    main()
