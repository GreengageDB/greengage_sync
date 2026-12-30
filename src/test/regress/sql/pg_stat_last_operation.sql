CREATE SCHEMA mdt_test;
SET search_path = mdt_test;

-- CREATE VIEW
CREATE VIEW
	pg_stat_last_operation_testview AS
SELECT
	c.relname AS objname, staactionname AS actionname, stasubtype AS subtype
FROM
	pg_stat_last_operation lo
		JOIN pg_catalog.pg_class c ON (
			c.oid = lo.objid
		)
		JOIN pg_catalog.pg_namespace nsp ON (
			c.relnamespace = nsp.oid AND nsp.nspname = 'mdt_test'
		)
ORDER BY
	statime;  

CREATE VIEW
	pg_stat_last_operation_testview_schema AS
SELECT lo.staactionname,
       lo.stasubtype,
       ns.nspname
FROM   pg_stat_last_operation lo
       join pg_class c
         ON lo.classid = c.oid
       join pg_namespace ns
         ON c.relname = 'pg_namespace'
            AND lo.objid = ns.oid;

SELECT * FROM pg_stat_last_operation_testview WHERE actionname = 'CREATE';
 
-- CREATE TABLE
CREATE TABLE pg_stat_last_operation_test (foo int) DISTRIBUTED BY (foo);

CREATE TABLE mdt_test_part1 (
  id int,
  rank int,
  year date,
  gender char(1))
DISTRIBUTED BY (id, gender, year)
PARTITION BY list (gender)
SUBPARTITION BY range (year)
SUBPARTITION TEMPLATE (start (date '2001-01-01'))
(VALUES ('M'), VALUES ('F'));
ALTER TABLE mdt_test_part1 ADD DEFAULT PARTITION default_part;

CREATE TABLE mdt_all_types (
  a int,
  col001 char DEFAULT 'z',
  col002 numeric,
  col003 boolean DEFAULT false,
  col004 bit(3) DEFAULT '111',
  col005 text DEFAULT 'pookie',
  col006 integer[] DEFAULT '{5, 4, 3, 2, 1}',
  col007 character varying(512) DEFAULT 'Now is the time',
  col008 character varying DEFAULT 'Now is the time',
  col009 character varying(512)[],
  col010 numeric(8),
  col011 int,
  col012 double precision,
  col013 bigint,
  col014 char(8),
  col015 bytea,
  col016 timestamp with time zone,
  col017 interval,
  col018 cidr,
  col019 inet,
  col020 macaddr,
  col021 serial,
  col022 money,
  col023 bigserial,
  col024 timetz,
  col025 circle,
  col026 box,
  col027 name,
  col028 path,
  col029 int2,
  col031 bit varying(256),
  col032 date,
  col034 lseg,
  col035 point,
  col036 polygon,
  col037 real,
  col039 time,
  col040 timestamp
)
WITH (appendonly=true);

SELECT * FROM pg_stat_last_operation_testview WHERE actionname = 'CREATE';

-- CREATE TABLE .. PARTITION OF
CREATE TABLE mdt_test_newpart PARTITION OF mdt_test_part1 FOR VALUES IN ('X');

-- ATTACH PARTITION
CREATE TABLE mdt_test_newpart2 (
  id int,
  rank int,
  year date,
  gender char(1))
DISTRIBUTED BY (id, gender, year);
ALTER TABLE mdt_test_part1 ATTACH PARTITION mdt_test_newpart2 FOR VALUES IN ('Y');

-- DETACH PARTITION
CREATE TABLE mdt_test_detach PARTITION OF mdt_test_part1 FOR VALUES IN ('Z');
ALTER TABLE mdt_test_part1 DETACH PARTITION mdt_test_detach;

-- DROP PARTITION
ALTER TABLE mdt_test_part1 DROP PARTITION FOR ('Y');

-- GRANT
GRANT ALL ON mdt_all_types TO public;
SELECT * FROM pg_stat_last_operation_testview WHERE actionname = 'PRIVILEGE';

-- VACUUM
VACUUM ANALYZE mdt_all_types ;
SELECT * FROM pg_stat_last_operation_testview WHERE actionname in ('VACUUM','ANALYZE');
SELECT * FROM pg_stat_last_operation_testview WHERE objname like ('mdt_all_%');

-- TRUNCATE
SELECT * FROM pg_stat_last_operation_testview WHERE actionname = 'TRUNCATE';
INSERT INTO pg_stat_last_operation_test SELECT generate_series(1, 5);
TRUNCATE pg_stat_last_operation_test;
SELECT * FROM pg_stat_last_operation_testview WHERE actionname = 'TRUNCATE';

-- DROP TABLE
SELECT * FROM pg_stat_last_operation_testview WHERE actionname = 'DROP';
SELECT * FROM pg_stat_last_operation_testview WHERE objname like ('mdt_%');
DROP TABLE mdt_all_types;
SELECT * FROM pg_stat_last_operation_testview WHERE objname like ('mdt_%');
DROP TABLE mdt_test_part1;
SELECT * FROM pg_stat_last_operation_testview WHERE objname like ('mdt_%');

-- SCHEMA
CREATE SCHEMA mdt_schema;
SELECT * FROM pg_stat_last_operation_testview_schema WHERE nspname LIKE 'mdt_%';
DROP SCHEMA mdt_schema;
SELECT * FROM pg_stat_last_operation_testview_schema WHERE nspname LIKE 'mdt_%';

-- CREATE INDEX, REINDEX, CLUSTER, VACUUM FULL, ALTER TABLE with a rewrite and
-- REFRESH MATERIALIZED VIEW switch to the userid of the table owner before they
-- run index functions (CVE-2022-1552).  pg_stat_last_operation records the user
-- who issued the command.
CREATE ROLE mdt_index_owner NOLOGIN;
CREATE TABLE mdt_indexed (a int, b text) DISTRIBUTED BY (a);
INSERT INTO mdt_indexed SELECT g, 'x' || g FROM generate_series(1, 20) g;
ALTER TABLE mdt_indexed OWNER TO mdt_index_owner;
CREATE VIEW pg_stat_last_operation_testview_user AS
SELECT c.relname AS objname, lo.staactionname AS actionname, lo.stasubtype AS subtype,
       lo.stausename = current_user AS by_invoker,
       lo.stausename = 'mdt_index_owner' AS by_owner
FROM pg_stat_last_operation lo
     JOIN pg_class c ON c.oid = lo.objid
WHERE c.relname IN ('mdt_indexed_i', 'mdt_indexed_pk', 'mdt_indexed_c', 'mdt_indexed_v',
                    'mdt_indexed_a', 'mdt_mv_u');
CREATE VIEW pg_stat_last_operation_testview_segments AS
SELECT c.relname AS objname,
       s.staactionname AS actionname, s.stasubtype AS subtype,
       s.stausename = current_user AS by_invoker,
       s.stausename = 'mdt_index_owner' AS by_owner
FROM gp_dist_random('pg_stat_last_operation') s
     JOIN pg_class c ON c.oid = s.objid
WHERE c.relname IN ('mdt_indexed_i', 'mdt_indexed_pk', 'mdt_indexed_c', 'mdt_indexed_v',
                    'mdt_indexed_a', 'mdt_mv_u');
-- on_all_segments is true when each primary segment has one entry with the
-- same user.
CREATE VIEW pg_stat_last_operation_testview_segments_all AS
SELECT objname, actionname, subtype, by_invoker, by_owner,
       count(*) = (SELECT count(*) FROM gp_segment_configuration
                   WHERE role = 'p' AND content >= 0) AS on_all_segments
FROM pg_stat_last_operation_testview_segments
GROUP BY 1, 2, 3, 4, 5;

-- CREATE INDEX and PRIMARY KEY
CREATE INDEX mdt_indexed_i ON mdt_indexed(a);
ALTER TABLE mdt_indexed ADD CONSTRAINT mdt_indexed_pk PRIMARY KEY (a);
SELECT * FROM pg_stat_last_operation_testview_user ORDER BY 1, 2, 3;
SELECT * FROM pg_stat_last_operation_testview_segments_all ORDER BY 1, 2, 3;

-- REINDEX
REINDEX TABLE mdt_indexed;
SELECT * FROM pg_stat_last_operation_testview_user ORDER BY 1, 2, 3;
SELECT * FROM pg_stat_last_operation_testview_segments_all ORDER BY 1, 2, 3;

-- CLUSTER.  The index mdt_indexed_c is new, so its VACUUM/REINDEX entry comes
-- from this CLUSTER.
CREATE INDEX mdt_indexed_c ON mdt_indexed(b);
CLUSTER mdt_indexed USING mdt_indexed_i;
SELECT * FROM pg_stat_last_operation_testview_user ORDER BY 1, 2, 3;
SELECT * FROM pg_stat_last_operation_testview_segments_all ORDER BY 1, 2, 3;

-- VACUUM FULL.  The index mdt_indexed_v is new, so its VACUUM/REINDEX entry
-- comes from this VACUUM FULL.
CREATE INDEX mdt_indexed_v ON mdt_indexed(b);
VACUUM FULL mdt_indexed;
SELECT * FROM pg_stat_last_operation_testview_user ORDER BY 1, 2, 3;
SELECT * FROM pg_stat_last_operation_testview_segments_all ORDER BY 1, 2, 3;

-- ALTER TABLE with a rewrite.  The command does not switch the userid.  The
-- index mdt_indexed_a is new, so its VACUUM/REINDEX entry comes from this
-- ALTER TABLE.
CREATE INDEX mdt_indexed_a ON mdt_indexed(b);
ALTER TABLE mdt_indexed ALTER COLUMN b TYPE varchar(100);
SELECT * FROM pg_stat_last_operation_testview_user ORDER BY 1, 2, 3;
SELECT * FROM pg_stat_last_operation_testview_segments_all ORDER BY 1, 2, 3;

-- REFRESH MATERIALIZED VIEW.  The plan of the data query carries the user
-- that issued the command to the segments.
ANALYZE mdt_indexed;
CREATE MATERIALIZED VIEW mdt_mv AS
SELECT a, count(*) AS c FROM mdt_indexed GROUP BY a DISTRIBUTED BY (a);
CREATE UNIQUE INDEX mdt_mv_u ON mdt_mv(a);
ALTER TABLE mdt_mv OWNER TO mdt_index_owner;
GRANT USAGE ON SCHEMA mdt_test TO mdt_index_owner;
REFRESH MATERIALIZED VIEW mdt_mv;
SELECT * FROM pg_stat_last_operation_testview_user ORDER BY 1, 2, 3;
SELECT * FROM pg_stat_last_operation_testview_segments_all ORDER BY 1, 2, 3;

DROP MATERIALIZED VIEW mdt_mv;
DROP TABLE mdt_indexed;
DROP VIEW pg_stat_last_operation_testview_segments_all;
DROP VIEW pg_stat_last_operation_testview_segments;
DROP VIEW pg_stat_last_operation_testview_user;
REVOKE USAGE ON SCHEMA mdt_test FROM mdt_index_owner;
DROP ROLE mdt_index_owner;
