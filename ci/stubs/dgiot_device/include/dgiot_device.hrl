%% --- CI COMPILE-ONLY STUB ---------------------------------------------------
%% Stand-in for dgiot_device/include/dgiot_device.hrl (dgiot platform internal,
%% not on Hex). Included by exactly two modules:
%%
%%   src/dgiot_product_iotdb.erl:4
%%   src/utils/dgiot_device_iotdb.erl:4
%%
%% Macro/record inventory: ZERO. A full scan of src/ found no ?MACRO and no
%% #record{} name that has to come from this header -- every macro actually used
%% is either defined locally in the module or in the repo's own include/*.hrl
%% (dgiot_iotdb.hrl, dgiot_tdengine.hrl). Both -include_lib lines above are
%% therefore currently dead weight, and the stub only has to exist and parse.
%%
%% This is deliberate, not laziness: if a later commit starts using a
%% dgiot_device macro or record, erlc will fail here with "undefined macro" or
%% "record ... undefined", which is exactly the drift alarm this check exists
%% for. Do not pre-guess the contents of the real header to silence that.
%%------------------------------------------------------------------------------
-ifndef(DGIOT_DEVICE_HRL_CI_STUB).
-define(DGIOT_DEVICE_HRL_CI_STUB, true).

-endif.
