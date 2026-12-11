# IoTDB REST Channel

An Erlang channel integration for sending device data to IoTDB and querying
stored measurements through IoTDB REST v2.

## Configuration

Create a channel with type `IOTDB` and configure:

| Parameter | Meaning |
| --- | --- |
| `ip` | IoTDB REST host |
| `port` | IoTDB REST port |
| `username` | REST username |
| `password` | REST password |
| `root` | Allowed storage path prefix |
| `db` | Database naming strategy; databases can be created per product or per channel |
| `model` | Storage model: `tree` (default) or `table` |
| `tableDatabase` | Database name used by table mode |
| `tableName` | Table name used by table mode |
| `timeout` | REST request timeout in milliseconds |
| `ssl` | Whether to use HTTPS |

When products are bound to the channel, the connector creates their databases.
Device measurements are written with the REST v2 `insertRecords` API. Product,
device, and measurement identifiers are encoded as hex path segments to prevent
arbitrary identifiers from injecting SQL path components. Product properties
determine IoTDB types; unmapped records infer types from their Erlang values.

Tree mode remains the default and uses the REST v2 query, non-query, and record
insertion endpoints. Table mode writes rows to a shared table with timestamp,
device path, and field columns, and uses the table REST query and non-query
endpoints. The channel creates missing fields idempotently as schemas expand.

The adapter exposes `dgiot_iotdb_adapter:save/1,2,3` and `save_sql/2,3`.
Device history and product queries are provided by `dgiot_device_iotdb` and
`dgiot_product_iotdb`. The REST handler and API schema are in
`src/handler/dgiot_iotdb_handler.erl` and `priv/swagger/swagger_iotdb.json`.
Backup export and import are available through `dgiot_iotdb_dump`.

The connector uses `/rest/v2/query`, `/rest/v2/nonQuery`, and
`/rest/v2/insertRecords`. Enable REST v2 on the server and authorize the
configured account to create databases and timeseries.

## Continuous integration

CI is a **compile-only** check, not a runtime CI: it runs `erlc` over every
module in `src/` against `ci/stubs/` (`make check-compile` locally). The dgiot
platform headers (`dgiot/include/logger.hrl`,
`dgiot_device/include/dgiot_device.hrl`) are not published on Hex, so those
stubs only guarantee that the sources parse and that macro references resolve
-- they say nothing about runtime behaviour, and eunit is not run.

## Tests

Run the unit tests with `rebar3 eunit`. The REST round-trip test is skipped
unless all of these environment variables are set:

```powershell
$env:IOTDB_REST_URL = 'http://127.0.0.1:18080'
$env:IOTDB_REST_USERNAME = 'root'
$env:IOTDB_REST_PASSWORD = 'root'
rebar3 eunit
```

The opt-in test creates a temporary database with a randomized name, inserts
one point, queries it back, and drops the database in an `after` cleanup block.
It is omitted from the EUnit suite when the endpoint variables are unset.

## Provenance

This project is the Apache IoTDB counterpart of [`dgiot/dgiot_tdengine`](https://github.com/dgiot/dgiot_tdengine), a TDengine sink integration. Upstream is licensed under Apache-2.0; any upstream code adapted for IoTDB remains under that license. Attribution is recorded in [NOTICE](NOTICE).
