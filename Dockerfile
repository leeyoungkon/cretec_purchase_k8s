FROM python:3.12-slim
WORKDIR /app
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY simulate.py initialize.py 01_schema.sql 02_seed.sql ./
USER 10001
CMD ["python","simulate.py","--interval","10"]
