%% --- CI COMPILE-ONLY STUB ---------------------------------------------------
%% Stand-in for dgiot/include/logger.hrl. The real header ships inside the dgiot
%% platform; dgiot is not published on Hex, so `rebar3 compile` can never resolve
%% -include_lib("dgiot/include/logger.hrl") in a standalone checkout.
%%
%% Macro inventory: this file defines EVERY ?LOG(...) macro reference found in
%% src/ -- there are 6 live call sites, and `erlc` fails with
%% "undefined macro 'LOG/3'" if one is missing:
%%
%%   ?LOG/3 -- 6 call sites, in 3 modules
%%     src/dgiot_iotdb_adapter.erl:28,47
%%     src/dgiot_iotdb_channel.erl:140,144,174
%%     src/handler/dgiot_iotdb_handler.erl:16
%%
%% No ?LOG/2 call site exists any more, so only ?LOG/3 is defined here; the real
%% logger.hrl has both. No other macro from the real header (levels, ?LOG_ERROR/3,
%% metadata helpers, ...) is referenced anywhere in src/, which is why nothing
%% else is stubbed here.
%%
%% The header is included by 6 modules: src/dgiot_iotdb.erl:3,
%% src/dgiot_iotdb_adapter.erl:3, src/dgiot_iotdb_channel.erl:5,
%% src/dgiot_product_iotdb.erl:3, src/handler/dgiot_iotdb_handler.erl:5 and
%% src/utils/dgiot_device_iotdb.erl:3.
%%
%% HONESTY CLAUSE: this is not the real logger. The real macros hand the message
%% to the EMQX/dgiot logger handler. These expand to the atom `ok`, so a green
%% build proves only that the call sites parse and that ?LOG references resolve.
%% It proves nothing about log levels, formatting, or runtime behaviour.
%%------------------------------------------------------------------------------
-ifndef(DGIOT_LOGGER_HRL_CI_STUB).
-define(DGIOT_LOGGER_HRL_CI_STUB, true).

%% ?LOG/3 -- 6 call sites; see the inventory above for file:line.
-define(LOG(Level, Format, Args), ok).

-endif.
