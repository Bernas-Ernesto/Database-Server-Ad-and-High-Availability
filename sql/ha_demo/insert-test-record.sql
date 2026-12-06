USE ha_demo;

INSERT INTO replication_test (node_name, message)
SELECT @@hostname, 'Galera replication validation';

SELECT LAST_INSERT_ID() AS replication_test_id;
