from sqlalchemy import text

DDL=[
    """CREATE TABLE IF NOT EXISTS etl_control.watermarks(
        source text PRIMARY KEY,
        watermark_column text,
        LAST_VALUE TEXT,
        updated_at TIMESTAMP WITH TIME ZONE DEFAULT now()
        )""",

        """CREATE TABLE IF NOT EXISTS etl_control.run_log (
        run_id bigserial PRIMARY KEY,
        source text NOT NULL,
        batch_id text,
        started_at timestamptz NOT NULL,
        finished_at timestamptz,
        duration_seconds numeric(10,2),
        rows_loaded integer,
        status text NOT NULL,
        error_message text)""",


]


def ensure_control_tables_exist(engine):
    with engine.begin() as conn:
        for ddl in DDL:
            conn.execute(text(ddl))



def log_run(engine,source,batch_id,started_at,finished_at,duration_seconds,rows_loaded,status,error_message=None):
    try:
        with engine.begin() as conn:
            conn.execute(
                text("""INSERT INTO etl_control.run_log(
                    source,batch_id,started_at,finished_at,duration_seconds,rows_loaded,status,error_message)
                    values(:source,:batch_id,:started_at,:finished_at,:duration_seconds,:rows_loaded,:status,:error_message)"""),
                    {
                    "source": source,
                    "batch_id": batch_id,
                    "started_at": started_at,
                    "finished_at": finished_at,
                    "duration_seconds": round(duration_seconds, 2),
                    "rows_loaded": rows_loaded,
                    "status": status,
                    "error_message": error_message,
                     },
            )


    except Exception as e:
        print(f"Error logging run: {e}")