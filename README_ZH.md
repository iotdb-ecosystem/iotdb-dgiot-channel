# IoTDB REST 通道

此 Erlang 通道通过 REST 接口存储设备数据，并支持按设备查询历史数据。

## 配置

创建类型为 `IOTDB` 的通道并设置以下参数：

| 参数 | 说明 |
| --- | --- |
| `ip` | REST 服务地址 |
| `port` | REST 服务端口 |
| `username` | REST 用户名 |
| `password` | REST 密码 |
| `root` | 层级存储路径前缀 |
| `db` | 数据库划分方式，可按产品或通道划分 |
| `model` | 存储模型，`tree` 为默认值，也可选 `table` |
| `tableDatabase` | 表模型使用的数据库名称 |
| `tableName` | 表模型使用的数据表名称 |
| `timeout` | REST 请求超时，单位毫秒 |
| `ssl` | 是否启用 HTTPS |

树模型使用 REST v2 查询、非查询和记录写入接口。表模型将数据写入共享数据表，包含时间、设备路径和测量字段，并使用表模型查询及非查询接口。新增字段会以幂等方式补充到已有表结构中。

产品属性用于确定测量字段类型；未映射的记录会根据 Erlang 值推断类型。产品、设备和测量标识会编码为十六进制路径片段，避免将任意标识直接拼入层级路径。

通道适配器位于 `dgiot_iotdb_adapter`，设备历史数据和产品查询分别由 `dgiot_device_iotdb` 与 `dgiot_product_iotdb` 提供。REST API 描述文件位于 `priv/swagger/swagger_iotdb.json`。

## 测试

运行单元测试：

```sh
rebar3 eunit
```

REST 往返测试需要设置 `IOTDB_REST_URL`、`IOTDB_REST_USERNAME` 和 `IOTDB_REST_PASSWORD`。该测试会创建随机命名的临时数据库，写入并读取一条记录，最后清理临时数据库。

## 上游来源

本项目是 [`dgiot/dgiot_tdengine`](https://github.com/dgiot/dgiot_tdengine) 的 Apache IoTDB 对应实现，该上游是面向 TDengine 的数据管道集成。上游采用 Apache-2.0 协议，本项目改编自上游的部分沿用该协议，署名见 [NOTICE](NOTICE)。
