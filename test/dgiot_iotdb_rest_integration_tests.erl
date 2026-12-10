-module(dgiot_iotdb_rest_integration_tests).

-include_lib("eunit/include/eunit.hrl").

iotdb_rest_roundtrip_test_() ->
    case test_context() of
        {ok, Context} -> {timeout, 60, fun() -> roundtrip(Context) end};
        unavailable -> []
    end.

test_context() ->
    case {os:getenv("IOTDB_REST_URL"), os:getenv("IOTDB_REST_USERNAME"), os:getenv("IOTDB_REST_PASSWORD")} of
        {[_ | _] = Url, [_ | _] = UserName, [_ | _] = Password} ->
            {ok, #{<<"url">> => list_to_binary(Url),
                <<"username">> => list_to_binary(UserName),
                <<"password">> => list_to_binary(Password),
                <<"timeout">> => 10000,
                <<"root">> => <<"root.dgiot_test">>}};
        _ ->
            unavailable
    end.

roundtrip(Context) ->
    {ok, _} = application:ensure_all_started(inets),
    {ok, _} = application:ensure_all_started(crypto),
    Random = crypto:strong_rand_bytes(8),
    Unique = binary:encode_hex(Random),
    Database = dgiot_iotdb_select:database(maps:get(<<"root">>, Context), <<"rest_test_", Random/binary>>),
    ProductId = <<"product_", Unique/binary>>,
    DeviceId = <<"device_", Unique/binary>>,
    Device = dgiot_iotdb_select:device_path(Database, ProductId, DeviceId),
    Field = <<"temperature">>,
    Measurement = dgiot_iotdb_field:measurement(Field),
    ok = create_isolated_database(Context, Database),
    try
        {ok, _} = dgiot_iotdb_http:non_query(Context,
            dgiot_iotdb_select:create_timeseries(Device, Field, <<"DOUBLE">>)),
        Timestamp = erlang:system_time(millisecond),
        Payload = #{
            <<"timestamps">> => [Timestamp],
            <<"measurements_list">> => [[Measurement]],
            <<"data_types_list">> => [[<<"DOUBLE">>]],
            <<"values_list">> => [[42.5]],
            <<"devices">> => [Device],
            <<"is_aligned">> => false
        },
        {ok, _} = dgiot_iotdb_http:insert_records(Context, Payload),
        Sql = <<"SELECT ", Measurement/binary, " FROM ", Device/binary,
            " WHERE time = ", (integer_to_binary(Timestamp))/binary>>,
        {ok, #{<<"results">> := [Row]}} = dgiot_iotdb_http:query(Context, Sql),
        ?assertEqual(Timestamp, maps:get(<<"createdat">>, Row)),
        ?assertEqual(42.5, maps:get(Field, Row))
    after
        drop_isolated_database(Context, Database)
    end.

create_isolated_database(Context, Database) ->
    case dgiot_iotdb_http:non_query(Context, dgiot_iotdb_select:create_database(Database)) of
        {ok, #{<<"code">> := Code} = Result} when Code =/= 0, Code =/= 200 ->
            erlang:error({test_database_creation_failed, Result});
        {ok, _} -> ok;
        Error -> erlang:error({test_database_creation_failed, Error})
    end.

drop_isolated_database(Context, Database) ->
    Sql = <<"DROP DATABASE ", Database/binary>>,
    case dgiot_iotdb_http:non_query(Context, Sql) of
        {ok, _} -> ok;
        Error -> erlang:error({test_database_cleanup_failed, Error})
    end.
