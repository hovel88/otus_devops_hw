#!/bin/bash
set -e

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
  CREATE USER tasker;
  GRANT ALL PRIVILEGES ON DATABASE postgres TO tasker;
  CREATE TABLE IF NOT EXISTS bus_tasks (
    id                    SERIAL      PRIMARY KEY,
    vgn                   varchar(32) NOT NULL CHECK (vgn <> ''),
    board_id              varchar(32) NOT NULL CHECK (board_id <> ''),
    task_route_id         varchar(32) NOT NULL CHECK (task_route_id <> ''),
    task_route_dir        integer     NOT NULL DEFAULT 0,
    task_order_number     integer     NOT NULL DEFAULT 0,
    task_trip_number      integer     NOT NULL DEFAULT 0,
    task_table_number     integer     NOT NULL DEFAULT 0,
    task_trip_short_name  varchar(8)  NOT NULL CHECK (task_trip_short_name <> ''),
    task_trip_id          varchar(32) NOT NULL CHECK (task_trip_id <> ''),
    begin_task            time        DEFAULT '00:00:00',
    end_task              time        DEFAULT '23:59:59'
  );
  INSERT INTO bus_tasks (vgn, board_id, task_route_id, task_route_dir, task_order_number, task_trip_number, task_table_number, task_trip_short_name, task_trip_id, begin_task, end_task)
  VALUES
    ('1000', '777777777', '1', 0, 11, 12, 101, '00', '1', '00:00:00'::time, '03:59:59'::time),
    ('1000', '777777777', '1', 1, 11, 12, 102, '00', '1', '04:00:00'::time, '07:59:59'::time),
    ('1000', '777777777', '1', 0, 11, 12, 103, '00', '1', '09:00:00'::time, '11:59:59'::time),
    ('1000', '777777777', '1', 1, 11, 12, 104, '00', '1', '12:00:00'::time, '15:29:59'::time),
    ('1000', '777777777', '1', 0, 11, 12, 105, '00', '1', '15:30:00'::time, '18:59:59'::time),
    ('1000', '777777777', '1', 1, 11, 12, 106, '00', '1', '19:00:00'::time, '19:59:59'::time),
    ('1000', '777777777', '1', 0, 11, 12, 107, '00', '1', '20:00:00'::time, '20:59:59'::time),
    ('1000', '777777777', '1', 1, 11, 12, 108, '00', '1', '21:00:00'::time, '21:59:59'::time),
    ('1000', '777777777', '1', 0, 11, 12, 109, '00', '1', '22:00:00'::time, '22:59:59'::time),
    ('1000', '777777777', '1', 1, 11, 12, 110, '00', '1', '23:00:00'::time, '23:59:59'::time),
    ('2000', '777777777', '1877', 3, 1, 2, 3, '00', '55034', '00:00:00'::time, '23:59:59'::time);
EOSQL
