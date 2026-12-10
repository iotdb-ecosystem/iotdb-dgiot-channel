-module(dgiot_iotdb_table_tests).

-include_lib("eunit/include/eunit.hrl").

creates_table_schema_with_reserved_columns_test() ->
    ?assertEqual({ok, <<"CREATE DATABASE IF NOT EXISTS \"telemetry\"">>},
        dgiot_iotdb_table:create_database(<<"telemetry">>)),
    ?assertEqual({ok, <<"CREATE TABLE IF NOT EXISTS \"readings\" (\"time\" TIMESTAMP TIME, \"device_path\" STRING TAG, \"temp\" DOUBLE FIELD)">>},
        dgiot_iotdb_table:create_table(<<"readings">>, [{<<"temp">>, <<"DOUBLE">>}])).

rejects_unsafe_table_identifiers_test() ->
    ?assertEqual(false, dgiot_iotdb_table:valid_identifier(<<"readings; DROP TABLE x">>)),
    ?assertEqual({error, invalid_table_database}, dgiot_iotdb_table:create_database(<<"bad.name">>)),
    ?assertEqual({error, invalid_table_name}, dgiot_iotdb_table:create_table(<<"bad.name">>, [])).

adds_missing_field_idempotently_test() ->
    ?assertEqual({ok, <<"ALTER TABLE IF EXISTS \"readings\" ADD COLUMN IF NOT EXISTS \"temp\" DOUBLE FIELD">>},
        dgiot_iotdb_table:add_field(<<"readings">>, <<"temp">>, <<"DOUBLE">>)),
    ?assertEqual({error, invalid_table_schema},
        dgiot_iotdb_table:add_field(<<"readings">>, <<"time">>, <<"DOUBLE">>)).

insert_quotes_values_and_fills_missing_fields_test() ->
    Record = #{
        <<"device">> => <<"root.dgiot.dbx70.px31.dx31">>,
        <<"timestamp">> => 1700000000000,
        <<"fields">> => #{<<"label">> => <<"sensor's room">>, <<"temp">> => 21.5}
    },
    ?assertEqual({ok, <<"INSERT INTO \"readings\" (\"time\", \"device_path\", \"label\", \"temp\") VALUES (1700000000000, 'root.dgiot.dbx70.px31.dx31', 'sensor''s room', 21.5)">>},
        dgiot_iotdb_table:insert(<<"readings">>, Record,
            [{<<"label">>, <<"STRING">>}, {<<"temp">>, <<"DOUBLE">>}])).

builds_bounded_model_query_test() ->
    Query = #{
        <<"starttime">> => 1700000000000,
        <<"endtime">> => 1700000001000,
        <<"where">> => #{<<"temp">> => #{<<"$gt">> => 21}},
        <<"order">> => <<"-createdat">>,
        <<"limit">> => 10,
        <<"skip">> => 2
    },
    ?assertEqual({ok, <<"SELECT * FROM \"readings\" WHERE \"device_path\" = 'root.dgiot.dbx70.px31.dx31' AND \"time\" >= 1700000000000 AND \"time\" <= 1700000001000 AND \"temp\" > 21 ORDER BY \"time\" DESC LIMIT 10 OFFSET 2">>},
        dgiot_iotdb_table:select(<<"readings">>, <<"root.dgiot.dbx70.px31.dx31">>, Query)).
