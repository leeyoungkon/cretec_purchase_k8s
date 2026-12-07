"""Apply the bundled SQL scripts before starting the simulator."""
import os
from pathlib import Path

import pymysql
from pymysql.constants import CLIENT

ROOT = Path(__file__).resolve().parent


def main():
    with pymysql.connect(host=os.environ["DB_HOST"], port=int(os.environ["DB_PORT"]),
                         user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"],
                         charset="utf8mb4", connect_timeout=5,
                         client_flag=CLIENT.MULTI_STATEMENTS) as connection:
        with connection.cursor() as cursor:
            for filename in ("01_schema.sql", "02_seed.sql"):
                cursor.execute((ROOT / filename).read_text(encoding="utf-8"))
                while cursor.nextset():
                    pass
                print(f"Applied {filename}", flush=True)
        connection.commit()


if __name__ == "__main__":
    main()
