-module(dgiot_iotdb).
-include("dgiot_iotdb.hrl").
-include_lib("dgiot/include/logger.hrl").

-export([transaction/2, get_database/2, get_database/3, create_database/2, create_schemas/2,
    create_object/3, query_object/3, query_object/4, batch/2, get_channel/1, get_fields/1]).
-export([format_data/4, format_data/5, insert_records/2, insert_records/3,
    batch/3, batch_sql/2, batch_sql/3, get_device_path/3, get_device_path/4]).

transaction(ChannelId, Fun) when is_function(Fun, 1) ->
    case dgiot_channelx:call(?TYPE, ChannelId, config) of
        {ok, Config} when is_map(Config) -> Fun(Config);
        {error, Reason} -> {error, Reason};
        _ -> {error, channel_not_found}
    end.

get_database(Config, ChannelId, ProductId) when is_map(Config) ->
    Root = maps:get(<<"root">>, Config, ?DEFAULT_ROOT),
    DatabaseId = case maps:get(<<"db">>, Config, <<"ProductId">>) of
        <<"ChannelId">> -> ChannelId;
        _ -> ProductId
    end,
    dgiot_iotdb_select:database(Root, DatabaseId).

get_database(ChannelId, ProductId) ->
    get_database(channel_config(ChannelId), ChannelId, ProductId).

get_device_path(ChannelId, ProductId, DeviceId) ->
    Database = get_database(ChannelId, ProductId),
    dgiot_iotdb_select:device_path(Database, ProductId, DeviceId).

get_device_path(ChannelId, Config, ProductId, DeviceId) ->
    Database = get_database(Config, ChannelId, ProductId),
    dgiot_iotdb_select:device_path(Database, ProductId, DeviceId).

create_database(ChannelId, Database) ->
    transaction(ChannelId, fun(Config) ->
        create_database_with_context(Config, Database)
    end).

create_schemas(ChannelId, Schema) when is_map(Schema) ->
    transaction(ChannelId, fun(Config) ->
        case schema_target(ChannelId, Config, Schema) of
            {ok, Device, Database, Fields} ->
                create_schemas_with_context(ChannelId, Config, Device, Database, Fields);
            Error -> Error
        end
    end);
create_schemas(_ChannelId, _Schema) ->
    {error, invalid_schema}.

create_object(ChannelId, Device, Data) when is_binary(Device), is_map(Data) ->
    insert_records(ChannelId, [record_for_device(Device, Data)]);
create_object(_ChannelId, _Device, _Data) ->
    {error, invalid_record}.

query_object(ChannelId, Device, Query) when is_binary(Device), is_map(Query) ->
    query_object(ChannelId, maps:get(<<"productId">>, Query, <<>>), Device, Query);
query_object(_ChannelId, _Device, _Query) ->
    {error, invalid_query}.

query_object(ChannelId, ProductId, Device, Query) when is_binary(Device), is_map(Query) ->
    case dgiot_iotdb_select:valid_path(Device) of
        true -> transaction(ChannelId, fun(Config) ->
            case select_sql(Config, Device, ProductId, Query) of
                {ok, Sql} -> dgiot_iotdb_http:query(Config, Sql);
                Error -> Error
            end
        end);
        false -> {error, invalid_device_path}
    end;
query_object(_ChannelId, _ProductId, _Device, _Query) ->
    {error, invalid_query}.

batch(ChannelId, Records) ->
    insert_records(ChannelId, Records).

batch(ChannelId, Config, Records) ->
    insert_records(ChannelId, Config, Records).

insert_records(ChannelId, Payload) when is_map(Payload) ->
    transaction(ChannelId, fun(Config) -> insert_records(ChannelId, Config, Payload) end);
insert_records(ChannelId, Records) when is_list(Records) ->
    transaction(ChannelId, fun(Config) -> insert_records(ChannelId, Config, Records) end);
insert_records(_ChannelId, _Records) ->
    {error, invalid_records}.

insert_records(ChannelId, Config, Payload) when is_map(Payload) ->
    case maps:is_key(<<"devices">>, Payload) of
        true ->
            dgiot_iotdb_http:insert_records(Config, Payload);
        false -> insert_records(ChannelId, Config, [Payload])
    end;
insert_records(ChannelId, Config, Records) when is_list(Records) ->
        case normalize_records(ChannelId, Config, Records, []) of
            {ok, []} -> {ok, #{<<"code">> => 200, <<"message">> => <<"no records">>}};
            {ok, Normalized} ->
                case ensure_record_schemas(ChannelId, Config, Normalized) of
                    ok ->
                        case maps:get(<<"model">>, Config, <<"tree">>) of
                            <<"table">> -> dgiot_iotdb_http:insert_records(Config, #{<<"records">> => Normalized});
                            _ -> dgiot_iotdb_http:insert_records(Config, records_payload(Normalized))
                        end;
                    Error -> Error
                end;
            Error -> Error
        end;
insert_records(_ChannelId, _Config, _Records) ->
    {error, invalid_records}.

batch_sql(ChannelId, Sql) when is_binary(Sql) ->
    transaction(ChannelId, fun(Config) -> dgiot_iotdb_http:non_query(Config, Sql) end);
batch_sql(_ChannelId, _Sql) ->
    {error, invalid_sql}.

batch_sql(_ChannelId, Config, Sql) when is_map(Config), is_binary(Sql) ->
    dgiot_iotdb_http:non_query(Config, Sql);
batch_sql(_ChannelId, _Config, _Sql) ->
    {error, invalid_sql}.

get_channel(ProductId) ->
    case dgiot_data:lookup({ProductId, ?TYPE}) of
        {ok, ChannelId} -> {ok, ChannelId};
        {error, not_find} -> {error, not_find_iotdb}
    end.

get_fields(ProductId) when is_binary(ProductId) ->
    case dgiot_product:lookup_prod(ProductId) of
        {ok, #{<<"thing">> := Thing}} -> dgiot_iotdb_field:get_fields(Thing);
        _ -> []
    end;
get_fields(#{<<"thing">> := Thing}) ->
    dgiot_iotdb_field:get_fields(Thing);
get_fields(Thing) when is_map(Thing) ->
    dgiot_iotdb_field:get_fields(Thing);
get_fields(_) ->
    [].

format_data(ChannelId, ProductId, DevAddr, Data) when is_map(Data) ->
    DeviceId = dgiot_parse:get_deviceid(ProductId, dgiot_utils:to_binary(DevAddr)),
    Device = get_device_path(ChannelId, ProductId, DeviceId),
    Fields = get_fields(ProductId),
    record_for_device(Device, Data, Fields);
format_data(_ChannelId, _ProductId, _DevAddr, _Data) ->
    {error, invalid_record}.

format_data(_ChannelId, Config, ProductId, DevAddr, Data) when is_map(Config), is_map(Data) ->
    DeviceId = dgiot_parse:get_deviceid(ProductId, dgiot_utils:to_binary(DevAddr)),
    Device = get_device_path(_ChannelId, Config, ProductId, DeviceId),
    record_for_device(Device, Data, get_fields(ProductId));
format_data(_ChannelId, _Config, _ProductId, _DevAddr, _Data) ->
    {error, invalid_record}.

channel_config(ChannelId) ->
    case dgiot_channelx:call(?TYPE, ChannelId, config) of
        {ok, Config} when is_map(Config) -> Config;
        _ -> #{}
    end.

create_database_with_context(Config, Database) ->
    case maps:get(<<"model">>, Config, <<"tree">>) of
        <<"table">> ->
            case dgiot_iotdb_table:create_database(maps:get(<<"database">>, Config, <<"dgiot">>)) of
                {ok, Sql} -> dgiot_iotdb_http:non_query(Config, Sql);
                Error -> Error
            end;
        _ ->
            Root = maps:get(<<"root">>, Config, ?DEFAULT_ROOT),
            DatabasePath = normalize_database(Root, Database),
            dgiot_iotdb_http:non_query(Config, dgiot_iotdb_select:create_database(DatabasePath))
    end.

normalize_database(Root, Database) when is_binary(Database) ->
    SafeRoot = safe_root(Root),
    Prefix = <<SafeRoot/binary, ".">>,
    case {binary:match(Database, Prefix), re:run(Database, <<"^root(?:\\.[A-Za-z_][A-Za-z0-9_]*)+$">>, [{capture, none}])} of
        {{0, _}, match} -> Database;
        _ -> dgiot_iotdb_select:database(SafeRoot, Database)
    end;
normalize_database(Root, Database) ->
    dgiot_iotdb_select:database(Root, dgiot_utils:to_binary(Database)).

safe_root(Root) ->
    case re:run(Root, <<"^root(?:\\.[A-Za-z_][A-Za-z0-9_]*)*$">>, [{capture, none}]) of
        match -> Root;
        nomatch -> ?DEFAULT_ROOT
    end.

schema_target(ChannelId, Config, Schema) ->
    Fields = case maps:find(<<"fields">>, Schema) of
        {ok, FieldList} -> normalize_fields(FieldList);
        error ->
            case maps:find(<<"thing">>, Schema) of
                {ok, Thing} -> dgiot_iotdb_field:get_fields(Thing);
                error -> []
            end
    end,
    case maps:find(<<"device">>, Schema) of
        {ok, Device} when is_binary(Device) ->
            Database = database_for_schema(ChannelId, Config, Schema, Device),
            {ok, Device, Database, Fields};
        _ ->
            case {maps:find(<<"productId">>, Schema), maps:find(<<"deviceId">>, Schema)} of
                {{ok, ProductId}, {ok, DeviceId}} ->
                    Database = case maps:find(<<"database">>, Schema) of
                        {ok, Db} -> normalize_database(maps:get(<<"root">>, Config, ?DEFAULT_ROOT), Db);
                        error -> get_database(Config, ChannelId, ProductId)
                    end,
                    Device = dgiot_iotdb_select:device_path(Database, ProductId, DeviceId),
                    {ok, Device, Database, Fields};
                _ -> {error, missing_device_path}
            end
    end.

database_for_schema(ChannelId, Config, Schema, Device) ->
    case maps:find(<<"database">>, Schema) of
        {ok, Database} -> normalize_database(maps:get(<<"root">>, Config, ?DEFAULT_ROOT), Database);
        error ->
            case dgiot_iotdb_select:database_from_device(Device) of
                {ok, Database} -> Database;
                error -> get_database(Config, ChannelId, maps:get(<<"productId">>, Schema, <<"unknown">>))
            end
    end.

create_schemas_with_context(ChannelId, Config, Device, Database, Fields0) ->
    Fields = normalize_fields(Fields0),
    case maps:get(<<"model">>, Config, <<"tree">>) of
        <<"table">> -> ensure_table_schema(ChannelId, Config, Fields);
        _ -> create_tree_schemas(Config, Device, Database, Fields)
    end.

create_tree_schemas(Config, Device, Database, Fields) ->
    case dgiot_iotdb_select:valid_path(Device) of
        false -> {error, invalid_device_path};
        true ->
            case dgiot_iotdb_select:database_from_device(Device) of
                {ok, _} -> create_schemas_with_valid_path(Config, Device, Database, Fields);
                error -> {error, invalid_device_path}
            end
    end.

create_schemas_with_valid_path(Config, Device, Database, Fields) ->
    case dgiot_iotdb_http:non_query(Config, dgiot_iotdb_select:create_database(Database)) of
        {ok, _} -> create_timeseries(Config, Device, Fields, []);
        Error -> Error
    end.

create_table_schema(Config, Fields) ->
    DatabaseSql = dgiot_iotdb_table:create_database(maps:get(<<"database">>, Config, <<"dgiot">>)),
    case DatabaseSql of
        {ok, Sql} ->
            case dgiot_iotdb_http:non_query(Config, Sql) of
                {ok, _} ->
                    Table = maps:get(<<"table">>, Config, <<"telemetry">>),
                    case dgiot_iotdb_table:create_table(Table, Fields) of
                        {ok, TableSql} ->
                            case dgiot_iotdb_http:non_query(Config, TableSql) of
                                {ok, _} -> ensure_table_fields(Config, Table, Fields, []);
                                Error -> Error
                            end;
                        Error -> Error
                    end;
                Error -> Error
            end;
        Error -> Error
    end.

ensure_table_schema(ChannelId, Config, Fields) ->
    Database = maps:get(<<"database">>, Config, <<"dgiot">>),
    Table = maps:get(<<"table">>, Config, <<"telemetry">>),
    SchemaKey = {iotdb_table_schema, ChannelId, maps:get(<<"url">>, Config, <<>>), Database, Table},
    case dgiot_data:get(SchemaKey) of
        Existing when is_map(Existing) ->
            case table_schema_delta(Fields, Existing, []) of
                {ok, []} -> {ok, []};
                {ok, NewFields} ->
                    case create_table_schema(Config, NewFields) of
                        {ok, _} ->
                            dgiot_data:insert(SchemaKey, maps:merge(Existing, maps:from_list(NewFields))),
                            {ok, NewFields};
                        Error -> Error
                    end;
                Error -> Error
            end;
        _ ->
            case create_table_schema(Config, Fields) of
                {ok, _} ->
                    dgiot_data:insert(SchemaKey, maps:from_list(Fields)),
                    {ok, Fields};
                Error -> Error
            end
    end.

table_schema_delta([], _Existing, NewFields) ->
    {ok, lists:reverse(NewFields)};
table_schema_delta([{Field, Type} | Rest], Existing, NewFields) ->
    case maps:find(Field, Existing) of
        error -> table_schema_delta(Rest, Existing, [{Field, Type} | NewFields]);
        {ok, Type} -> table_schema_delta(Rest, Existing, NewFields);
        {ok, _} -> {error, conflicting_table_schema}
    end;
table_schema_delta([_ | _], _Existing, _NewFields) ->
    {error, invalid_table_schema}.

ensure_table_fields(_Config, _Table, [], Results) ->
    {ok, lists:reverse(Results)};
ensure_table_fields(Config, Table, [{Field, Type} | Rest], Results) ->
    case dgiot_iotdb_table:add_field(Table, Field, Type) of
        {ok, Sql} ->
            case dgiot_iotdb_http:non_query(Config, Sql) of
                {ok, Result} -> ensure_table_fields(Config, Table, Rest, [Result | Results]);
                Error -> Error
            end;
        Error -> Error
    end;
ensure_table_fields(_Config, _Table, [_ | _], _Results) ->
    {error, invalid_table_schema}.

select_sql(Config, Device, ProductId, Query) ->
    case maps:get(<<"model">>, Config, <<"tree">>) of
        <<"table">> -> dgiot_iotdb_table:select(maps:get(<<"table">>, Config, <<"telemetry">>), Device, Query);
        _ -> {ok, dgiot_iotdb_select:select(Device, ProductId, Query)}
    end.

create_timeseries(_Config, _Device, [], Results) ->
    {ok, lists:reverse(Results)};
create_timeseries(Config, Device, [{Field, Type} | Rest], Results) ->
    Sql = dgiot_iotdb_select:create_timeseries(Device, Field, Type),
    case dgiot_iotdb_http:non_query(Config, Sql) of
        {ok, Result} -> create_timeseries(Config, Device, Rest, [Result | Results]);
        Error -> Error
    end.

normalize_fields(Fields) when is_map(Fields) ->
    normalize_fields(maps:to_list(Fields));
normalize_fields(Fields) when is_list(Fields) ->
    lists:filtermap(fun
        ({Field, Type}) ->
            normalize_field(Field, Type);
        (#{<<"identifier">> := Field, <<"dataType">> := Type} = Spec) ->
            case maps:get(<<"isstorage">>, Spec, true) of
                false -> false;
                0 -> false;
                _ -> normalize_field(Field, Type)
            end;
        (Field) when is_binary(Field) -> normalize_field(Field, dgiot_iotdb_field:infer_type(null));
        (_) -> false
    end, Fields);
normalize_fields(_) ->
    [].

normalize_field(Field0, Type0) ->
    Field = dgiot_utils:to_binary(Field0),
    case Field of
        <<>> -> false;
        <<"createdat">> -> false;
        <<"time">> -> false;
        _ -> {true, {Field, dgiot_iotdb_field:get_type(Type0)}}
    end.

record_for_device(Device, Data) ->
    record_for_device(Device, Data, []).

record_for_device(Device, Data, Fields0) ->
    FieldValues = case maps:find(<<"fields">>, Data) of
        {ok, InputFields} when is_map(InputFields) -> InputFields;
        _ -> Data
    end,
    Declared = normalize_fields(Fields0),
    DeclaredFields = case Declared of
        [] -> inferred_fields(FieldValues);
        _ -> Declared
    end,
    Fields = case DeclaredFields of
        [] -> [];
        _ -> [Pair || {Field, _Type} = Pair <- DeclaredFields, maps:is_key(Field, FieldValues)]
    end,
    OutputFields = maps:from_list([{Field, maps:get(Field, FieldValues)} || {Field, _Type} <- Fields]),
    Timestamp = dgiot_iotdb_field:timestamp_ms(maps:get(<<"createdat">>, Data, maps:get(<<"time">>, Data, now))),
    #{<<"device">> => Device, <<"timestamp">> => Timestamp,
        <<"fields">> => OutputFields, <<"schema">> => DeclaredFields}.

inferred_fields(Data) ->
    lists:filtermap(fun({Field, Value}) ->
        case is_storage_value(Field) of
            true -> {true, {Field, dgiot_iotdb_field:infer_type(Value)}};
            false -> false
        end
    end, maps:to_list(Data)).

is_storage_value(<<>>) -> false;
is_storage_value(<<"createdat">>) -> false;
is_storage_value(<<"time">>) -> false;
is_storage_value(<<"timestamp">>) -> false;
is_storage_value(<<"addr">>) -> false;
is_storage_value(<<"devaddr">>) -> false;
is_storage_value(<<"dtuaddr">>) -> false;
is_storage_value(<<"product">>) -> false;
is_storage_value(<<"productId">>) -> false;
is_storage_value(<<"productid">>) -> false;
is_storage_value(<<"device">>) -> false;
is_storage_value(<<"deviceId">>) -> false;
is_storage_value(_) -> true.

normalize_records(_ChannelId, _Config, [], Acc) ->
    {ok, lists:reverse(Acc)};
normalize_records(ChannelId, Config, [Record | Rest], Acc) ->
    case normalize_record(ChannelId, Config, Record) of
        {ok, Normalized} -> normalize_records(ChannelId, Config, Rest, [Normalized | Acc]);
        Error -> Error
    end.

normalize_record(ChannelId, Config, {ProductId, DevAddr, Data}) when is_map(Data) ->
    normalize_formatted(format_data(ChannelId, Config, ProductId, DevAddr, Data));
normalize_record(ChannelId, Config, #{<<"productId">> := ProductId, <<"devaddr">> := DevAddr, <<"data">> := Data}) when is_map(Data) ->
    normalize_formatted(format_data(ChannelId, Config, ProductId, DevAddr, Data));
normalize_record(ChannelId, Config, #{<<"product">> := ProductId, <<"addr">> := DevAddr} = Data) ->
    normalize_formatted(format_data(ChannelId, Config, ProductId, DevAddr, Data));
normalize_record(_ChannelId, _Config, #{<<"device">> := Device} = Record) ->
    Data = maps:get(<<"fields">>, Record, #{}),
    Fields = maps:get(<<"schema">>, Record, []),
    {ok, (record_for_device(Device, Data, Fields))#{
        <<"timestamp">> => dgiot_iotdb_field:timestamp_ms(maps:get(<<"timestamp">>, Record, maps:get(<<"createdat">>, Record, now)))
    }};
normalize_record(_ChannelId, _Config, _Record) ->
    {error, invalid_record}.

normalize_formatted({error, _} = Error) -> Error;
normalize_formatted(Record) when is_map(Record) -> {ok, Record}.

ensure_record_schemas(_ChannelId, _Config, []) ->
    ok;
ensure_record_schemas(ChannelId, Config, Records) when is_list(Records) ->
    case maps:get(<<"model">>, Config, <<"tree">>) of
        <<"table">> ->
            case merge_schema_fields(Records) of
                {ok, Fields} -> ensure_table_schema(ChannelId, Config, Fields);
                Error -> Error
            end;
        _ -> ensure_tree_record_schemas(ChannelId, Config, Records)
    end.

ensure_tree_record_schemas(_ChannelId, _Config, []) ->
    ok;
ensure_tree_record_schemas(ChannelId, Config, [Record | Rest]) ->
    Device = maps:get(<<"device">>, Record),
    Fields = maps:get(<<"schema">>, Record, []),
    Database = database_from_device(Device),
    case ensure_database(ChannelId, Config, Database) of
        ok -> ensure_device_schemas(ChannelId, Config, Device, Database, Fields, Rest);
        Error -> Error
    end.

ensure_database(ChannelId, Config, Database) ->
    case dgiot_data:get({iotdb_database, ChannelId, Database}) of
        true -> ok;
        _ ->
            case dgiot_iotdb_http:non_query(Config, dgiot_iotdb_select:create_database(Database)) of
                {ok, _} ->
                    dgiot_data:insert({iotdb_database, ChannelId, Database}, true),
                    ok;
                Error -> Error
            end
    end.

ensure_device_schemas(ChannelId, Config, Device, Database, Fields, Rest) ->
    Existing = case dgiot_data:get({iotdb_schema, ChannelId, Device}) of
        Map when is_map(Map) -> Map;
        _ -> #{}
    end,
    NewFields = [{Field, Type} || {Field, Type} <- Fields, maps:get(Field, Existing, undefined) =/= Type],
    case NewFields of
        [] -> ensure_tree_record_schemas(ChannelId, Config, Rest);
        _ ->
            case create_schemas_with_context(ChannelId, Config, Device, Database, NewFields) of
                {ok, _} ->
                    dgiot_data:insert({iotdb_schema, ChannelId, Device},
                        lists:foldl(fun({Field, Type}, Acc) -> Acc#{Field => Type} end, Existing, NewFields)),
                    ensure_tree_record_schemas(ChannelId, Config, Rest);
                Error -> Error
            end
    end.

merge_schema_fields(Records) ->
    merge_schema_records(Records, #{}).

merge_schema_records([], Schema) ->
    {ok, lists:sort(maps:to_list(Schema))};
merge_schema_records([Record | Rest], Schema) ->
    Fields = maps:get(<<"schema">>, Record, []),
    case merge_schema_field_list(Fields, Schema) of
        {ok, Updated} -> merge_schema_records(Rest, Updated);
        Error -> Error
    end.

merge_schema_field_list([], Schema) ->
    {ok, Schema};
merge_schema_field_list([{Field, Type} | Rest], Schema) ->
    case maps:find(Field, Schema) of
        error -> merge_schema_field_list(Rest, Schema#{Field => Type});
        {ok, Type} -> merge_schema_field_list(Rest, Schema);
        {ok, _} -> {error, conflicting_table_schema}
    end;
merge_schema_field_list([_ | _], _Schema) ->
    {error, invalid_table_schema}.

records_payload(Records) ->
    Rows = [record_row(Record) || Record <- Records],
    #{
        <<"timestamps">> => [Timestamp || {Timestamp, _, _, _, _} <- Rows],
        <<"measurements_list">> => [Measurements || {_, Measurements, _, _, _} <- Rows],
        <<"data_types_list">> => [Types || {_, _, Types, _, _} <- Rows],
        <<"values_list">> => [Values || {_, _, _, Values, _} <- Rows],
        <<"devices">> => [Device || {_, _, _, _, Device} <- Rows],
        <<"is_aligned">> => false
    }.

record_row(Record) ->
    Device = maps:get(<<"device">>, Record),
    Fields = maps:get(<<"fields">>, Record),
    Schema = [{Field, Type} || {Field, Type} <- maps:get(<<"schema">>, Record, []), maps:is_key(Field, Fields)],
    Measurements = [dgiot_iotdb_field:measurement(Field) || {Field, _Type} <- Schema],
    Types = [Type || {_Field, Type} <- Schema],
    Values = [dgiot_iotdb_field:encode_value(Type, maps:get(Field, Fields)) || {Field, Type} <- Schema],
    {maps:get(<<"timestamp">>, Record), Measurements, Types, Values, Device}.

database_from_device(Device) ->
    case dgiot_iotdb_select:database_from_device(Device) of
        {ok, Database} -> Database;
        error -> <<"root.dgiot">>
    end.
