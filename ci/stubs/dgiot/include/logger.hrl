%% --- CI COMPILE-ONLY STUB ---------------------------------------------------
%% Stand-in for dgiot/include/logger.hrl. The real header ships inside the dgiot
%% platform; dgiot is not published on Hex, so `rebar3 compile` can never resolve
%% -include_lib("dgiot/include/logger.hrl") in a standalone checkout.
%%
%% Macro inventory: this file defines EVERY ?LOG(...) macro reference found in
%% src/ -- there are 46 live call sites, and `erlc` fails with
%% "undefined macro 'LOG/3'" if one is missing:
%%
%%   ?LOG/2 -- 1 call site
%%     src/pools/td_pool.erl:47
%%
%%   ?LOG/3 -- 45 call sites, in 12 modules
%%     src/dgiot_iotdb_adapter.erl:28,47
%%     src/dgiot_iotdb_channel.erl:140,144,174
%%     src/dgiot_tdengine.erl:79
%%     src/dgiot_tdengine_adapter.erl:33,84,126,141
%%     src/dgiot_tdengine_channel.erl:158,189,200,209,219,225,279,340,345,352,
%%                                      357,364,368,372,505,511
%%     src/handler/dgiot_iotdb_handler.erl:16
%%     src/handler/dgiot_tdengine_handler.erl:56,63,69,72,75,123
%%     src/pools/td_pool.erl:79,87,134,136,149,151
%%     src/pools/td_worker.erl:50,61,67,73,91,98
%%
%% Erlang keys macros by name AND arity, so ?LOG/2 and ?LOG/3 coexist; the real
%% logger.hrl needs both, and so does this stub. No other macro from the real
%% header (levels, ?LOG_ERROR/3, metadata helpers, ...) is referenced anywhere in
%% src/, which is why nothing else is stubbed here.
%%
%% HONESTY CLAUSE: this is not the real logger. The real macros hand the message
%% to the EMQX/dgiot logger handler. These expand to the atom `ok`, so a green
%% build proves only that the call sites parse and that ?LOG references resolve.
%% It proves nothing about log levels, formatting, or runtime behaviour.
%%------------------------------------------------------------------------------
-ifndef(DGIOT_LOGGER_HRL_CI_STUB).
-define(DGIOT_LOGGER_HRL_CI_STUB, true).

%% ?LOG/2 -- 1 call site: src/pools/td_pool.erl:47  (?LOG(info,"start")).
-define(LOG(Level, Format), ok).

%% ?LOG/3 -- 45 call sites; see the inventory above for file:line.
-define(LOG(Level, Format, Args), ok).

-endif.
