CREATE DATABASE IF NOT EXISTS cretec_sim CHARACTER SET utf8mb4;
USE cretec_sim;
CREATE TABLE IF NOT EXISTS supplier (
 supplier_id CHAR(3) PRIMARY KEY, supplier_name VARCHAR(60) NOT NULL,
 representative VARCHAR(30) NOT NULL, address VARCHAR(120) NOT NULL,
 credit_grade CHAR(1) NOT NULL, main_products VARCHAR(80) NOT NULL,
 contact VARCHAR(80) NOT NULL, lead_days INT UNSIGNED NOT NULL
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS item (
 item_id CHAR(3) PRIMARY KEY, item_name VARCHAR(80) NOT NULL,
 supplier_id CHAR(3) NOT NULL, unit VARCHAR(8) NOT NULL,
 unit_price INT UNSIGNED NOT NULL, mean_demand INT UNSIGNED NOT NULL,
 safety_stock INT UNSIGNED NOT NULL, on_hand INT UNSIGNED NOT NULL,
 target_stock INT UNSIGNED NOT NULL, lot_size INT UNSIGNED NOT NULL,
 FOREIGN KEY (supplier_id) REFERENCES supplier(supplier_id), CHECK(lot_size>0),
 CHECK(target_stock>safety_stock)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS sim_state (
 id INT PRIMARY KEY, next_day DATE NOT NULL, day_no INT UNSIGNED NOT NULL,
 rng_seed INT NOT NULL, CHECK(id=1)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS purchase_order (
 order_id BIGINT AUTO_INCREMENT PRIMARY KEY, supplier_id CHAR(3) NOT NULL,
 order_date DATE NOT NULL, UNIQUE(order_date,supplier_id),
 FOREIGN KEY(supplier_id) REFERENCES supplier(supplier_id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS purchase_order_line (
 line_id BIGINT AUTO_INCREMENT PRIMARY KEY, order_id BIGINT NOT NULL,
 item_id CHAR(3) NOT NULL, qty INT UNSIGNED NOT NULL, unit_price INT UNSIGNED NOT NULL,
 expected_date DATE NOT NULL, scheduled_arrival DATE NOT NULL,
 position_at_order INT UNSIGNED NOT NULL, threshold_qty INT UNSIGNED NOT NULL,
 UNIQUE(order_id,item_id), CHECK(qty>0), INDEX(scheduled_arrival),
 FOREIGN KEY(order_id) REFERENCES purchase_order(order_id), FOREIGN KEY(item_id) REFERENCES item(item_id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS goods_receipt (
 receipt_id BIGINT AUTO_INCREMENT PRIMARY KEY, line_id BIGINT NOT NULL,
 receipt_date DATE NOT NULL, qty INT UNSIGNED NOT NULL, CHECK(qty>0),
 UNIQUE(line_id,receipt_date), FOREIGN KEY(line_id) REFERENCES purchase_order_line(line_id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS daily_sales (
 business_date DATE NOT NULL, item_id CHAR(3) NOT NULL, demand INT UNSIGNED NOT NULL,
 sold INT UNSIGNED NOT NULL, lost INT UNSIGNED NOT NULL, PRIMARY KEY(business_date,item_id),
 CHECK(demand=sold+lost), FOREIGN KEY(item_id) REFERENCES item(item_id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS daily_inventory (
 business_date DATE NOT NULL, item_id CHAR(3) NOT NULL, opening INT UNSIGNED NOT NULL,
 received INT UNSIGNED NOT NULL, sold INT UNSIGNED NOT NULL, closing INT UNSIGNED NOT NULL,
 outstanding INT UNSIGNED NOT NULL, PRIMARY KEY(business_date,item_id),
 CHECK(opening+received=closing+sold), FOREIGN KEY(item_id) REFERENCES item(item_id)
) ENGINE=InnoDB;
CREATE OR REPLACE VIEW v_purchase AS
SELECT h.order_id,h.order_date,h.supplier_id,l.line_id,l.item_id,l.qty,l.unit_price,
 l.qty*l.unit_price AS amount,l.expected_date,COALESCE(r.received,0) AS received,
 l.qty-COALESCE(r.received,0) AS outstanding,r.last_receipt,
 CASE WHEN r.received=l.qty THEN 'RECEIVED' WHEN r.received>0 THEN 'PARTIAL' ELSE 'OPEN' END AS status
FROM purchase_order h JOIN purchase_order_line l ON h.order_id=l.order_id
LEFT JOIN (SELECT line_id,SUM(qty) AS received,MAX(receipt_date) AS last_receipt
           FROM goods_receipt GROUP BY line_id) r ON r.line_id=l.line_id;
