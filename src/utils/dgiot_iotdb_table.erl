-module(dgiot_iotdb_table).

-export([create_database/1, create_table/2, add_field/3, insert/3, select/3, valid_identifier/1]).

create_database(Database) ->
    case valid_identifier(Database) of
        true -> {ok, <<"CREATE DATABASE IF NOT EXISTS ", (quote_identifier(Database))/binary>>};
        false -> {error, invalid_table_database}
    end.

create_table(Table, Fields) ->
    case {valid_identifier(Table), normalize_fields(Fields)} of
        {true, {ok, Normalized}} ->
            Columns = [<<"\"time\" TIMESTAMP TIME">>, <<"\"device_path\" STRING TAG">> |
                [<<(quote_identifier(Field))/binary, " ", Type/binary, " FIELD">> || {Field, Type} <- Normalized]],
            {ok, <<"CREATE TABLE IF NOT EXISTS ", (quote_identifier(Table))/binary,
                " (", (join(Columns, <<", ">>))/binary, ")">>};
        {false, _} -> {error, invalid_table_name};
        {_, Error} -> Error
    end.

add_field(Table, Field, Type) ->
    case {valid_identifier(Table), valid_field(Field, Type)} of
        {true, true} ->
            {ok, <<"ALTER TABLE IF EXISTS ", (quote_identifier(Table))/binary,
                " ADD COLUMN IF NOT EXISTS ", (quote_identifier(Field))/binary, " ", Type/binary, " FIELD">>};
        {false, _} -> {error, invalid_table_name};
        {_, false} -> {error, invalid_table_schema}
    end.

insert(Table, Record, Fields0) ->
    case {valid_identifier(Table), normalize_fields(Fields0)} of
        {true, {ok, Fields}} ->
            Names = [quote_identifier(<<"time">>), quote_identifier(<<"device_path">>) |
                [quote_identifier(Field) || {Field, _Type} <- Fields]],
            RecordFields = maps:get(<<"fields">>, Record, #{}),
            Values = [integer_binary(maps:get(<<"timestamp">>, Record, 0)),
                quote_literal(maps:get(<<"device">>, Record, <<>>)) |
                [value_literal(Type, maps:get(Field, RecordFields, null)) || {Field, Type} <- Fields]],
            {ok, <<"INSERT INTO ", (quote_identifier(Table))/binary, " (",
                (join(Names, <<", ">>))/binary, ") VALUES (",
                (join(Values, <<", ">>))/binary, ")">>};
        {false, _} -> {error, invalid_table_name};
        {_, Error} -> Error
    end.

select(Table, Device, Query) when is_map(Query) ->
    case {valid_identifier(Table), is_binary(Device)} of
        {false, _} -> {error, invalid_table_name};
        {_, false} -> {error, invalid_device_path};
        {true, true} ->
            Filters = [<<(quote_identifier(<<"device_path">>))/binary, " = ", (quote_literal(Device))/binary>> |
                time_filters(Query) ++ field_filters(maps:get(<<"where">>, Query, #{}))],
            Where = case Filters of
                [] -> <<>>;
                _ -> <<" WHERE ", (join(Filters, <<" AND ">>))/binary>>
            end,
            Limit = limit(maps:get(<<"limit">>, Query, 5000)),
            Offset = offset(maps:get(<<"skip">>, Query, undefined)),
            Order = order(maps:get(<<"order">>, Query, undefined)),
            {ok, <<"SELECT * FROM ", (quote_identifier(Table))/binary, Where/binary,
                Order/binary, Limit/binary, Offset/binary>>}
    end;
select(_Table, _Device, _Query) ->
    {error, invalid_query}.

valid_identifier(Value) when is_binary(Value) ->
    re:run(Value, <<"^[A-Za-z_][A-Za-z0-9_]*$">>, [{capture, none}]) =:= match;
valid_identifier(_) ->
    false.

normalize_fields(Fields) when is_list(Fields) ->
    normalize_fields(Fields, []);
normalize_fields(_) ->
    {error, invalid_table_schema}.

normalize_fields([], Acc) ->
    {ok, lists:reverse(Acc)};
normalize_fields([{Field, Type} | Rest], Acc) when is_binary(Field), is_binary(Type) ->
    case {Field =/= <<>>, Field =/= <<"time">>, Field =/= <<"device_path">>, valid_type(Type)} of
        {true, true, true, true} -> normalize_fields(Rest, [{Field, Type} | Acc]);
        _ -> {error, invalid_table_schema}
    end;
normalize_fields([_ | _], _Acc) ->
    {error, invalid_table_schema}.

valid_type(<<"BOOLEAN">>) -> true;
valid_type(<<"INT32">>) -> true;
valid_type(<<"INT64">>) -> true;
valid_type(<<"FLOAT">>) -> true;
valid_type(<<"DOUBLE">>) -> true;
valid_type(<<"STRING">>) -> true;
valid_type(<<"DATE">>) -> true;
valid_type(<<"TIMESTAMP">>) -> true;
valid_type(<<"BLOB">>) -> true;
valid_type(_) -> false.

valid_field(Field, Type) when is_binary(Field), is_binary(Type) ->
    Field =/= <<>> andalso Field =/= <<"time">> andalso Field =/= <<"device_path">> andalso valid_type(Type);
valid_field(_, _) ->
    false.

time_filters(Query) ->
    Start = maps:get(<<"starttime">>, Query, undefined),
    End = maps:get(<<"endtime">>, Query, undefined),
    StartFilters = case Start of
        undefined -> [];
        _ -> [<<"\"time\" >= ", (integer_binary(dgiot_iotdb_field:timestamp_ms(Start)))/binary>>]
    end,
    case End of
        undefined -> StartFilters;
        _ -> StartFilters ++ [<<"\"time\" <= ", (integer_binary(dgiot_iotdb_field:timestamp_ms(End)))/binary>>]
    end.

field_filters(Where) when is_map(Where) ->
    lists:append([field_filter(Field, Value) || {Field, Value} <- maps:to_list(Where)]);
field_filters(_) ->
    [].

field_filter(<<"createdat">>, _Value) -> [];
field_filter(<<"time">>, _Value) -> [];
field_filter(Field, Operators) when is_binary(Field), is_map(Operators) ->
    Identifier = quote_identifier(Field),
    Ops = [{<<"$gt">>, <<" > ">>}, {<<"$gte">>, <<" >= ">>}, {<<"$lt">>, <<" < ">>},
        {<<"$lte">>, <<" <= ">>}, {<<"$ne">>, <<" <> ">>}, {<<"$eq">>, <<" = ">>}],
    [<<(Identifier)/binary, Op/binary, (query_value(Value))/binary>>
        || {Key, Op} <- Ops, {ok, Value} <- [maps:find(Key, Operators)]];
field_filter(Field, Value) when is_binary(Field) ->
    [<<(quote_identifier(Field))/binary, " = ", (query_value(Value))/binary>>];
field_filter(_Field, _Value) ->
    [].

value_literal(_Type, null) ->
    <<"NULL">>;
value_literal(<<"BOOLEAN">>, Value) ->
    case dgiot_iotdb_field:encode_value(<<"BOOLEAN">>, Value) of
        true -> <<"true">>;
        false -> <<"false">>;
        _ -> <<"NULL">>
    end;
value_literal(Type, Value) when Type =:= <<"INT32">>; Type =:= <<"INT64">>; Type =:= <<"FLOAT">>; Type =:= <<"DOUBLE">> ->
    numeric_literal(Value);
value_literal(<<"TIMESTAMP">>, Value) ->
    integer_binary(dgiot_iotdb_field:timestamp_ms(Value));
value_literal(<<"BLOB">>, Value) when is_binary(Value) ->
    <<"X'", (encode_hex(Value))/binary, "'">>;
value_literal(_Type, Value) ->
    quote_literal(to_binary(Value)).

numeric_literal(Value) when is_integer(Value) ->
    integer_to_binary(Value);
numeric_literal(Value) when is_float(Value) ->
    float_to_binary(Value, [short]);
numeric_literal(Value) ->
    Binary = to_binary(Value),
    case re:run(Binary, <<"^-?[0-9]+(?:\\.[0-9]+)?$">>, [{capture, none}]) of
        match -> Binary;
        nomatch -> <<"NULL">>
    end.

quote_identifier(Identifier) ->
    Escaped = binary:replace(Identifier, <<"\"">>, <<"\"\"">>, [global]),
    <<"\"", Escaped/binary, "\"">>.

quote_literal(Value) ->
    Escaped = binary:replace(to_binary(Value), <<"'">>, <<"''">>, [global]),
    <<"'", Escaped/binary, "'">>.

integer_binary(Value) when is_integer(Value) ->
    integer_to_binary(Value);
integer_binary(Value) ->
    to_binary(Value).

query_value(null) ->
    <<"NULL">>;
query_value(Value) when is_integer(Value) ->
    integer_to_binary(Value);
query_value(Value) when is_float(Value) ->
    numeric_literal(Value);
query_value(true) ->
    <<"true">>;
query_value(false) ->
    <<"false">>;
query_value(Value) ->
    quote_literal(to_binary(Value)).

limit(Value) when is_integer(Value), Value > 0 ->
    <<" LIMIT ", (integer_to_binary(min(Value, 100000)))/binary>>;
limit(_) ->
    <<" LIMIT 5000">>.

offset(Value) when is_integer(Value), Value > 0, Value =< 100000 ->
    <<" OFFSET ", (integer_to_binary(Value))/binary>>;
offset(_) ->
    <<>>.

order(<<"-createdat">>) -> <<" ORDER BY \"time\" DESC">>;
order(<<"createdat">>) -> <<" ORDER BY \"time\" ASC">>;
order(<<"-time">>) -> <<" ORDER BY \"time\" DESC">>;
order(<<"time">>) -> <<" ORDER BY \"time\" ASC">>;
order(_) -> <<>>.

join(Parts, Separator) ->
    iolist_to_binary(lists:join(Separator, Parts)).

encode_hex(Binary) ->
    << <<(hex_digit(Byte bsr 4)), (hex_digit(Byte band 16#0F))>> || <<Byte>> <= Binary >>.

hex_digit(Value) when Value < 10 -> $0 + Value;
hex_digit(Value) -> $a + Value - 10.

to_binary(Value) when is_binary(Value) -> Value;
to_binary(Value) when is_integer(Value) -> integer_to_binary(Value);
to_binary(Value) when is_float(Value) -> float_to_binary(Value, [compact]);
to_binary(Value) when is_atom(Value) -> atom_to_binary(Value, utf8);
to_binary(Value) when is_list(Value) -> iolist_to_binary(Value);
to_binary(Value) -> unicode:characters_to_binary(io_lib:format("~p", [Value])).
