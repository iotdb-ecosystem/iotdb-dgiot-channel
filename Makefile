## shallow clone for speed

REBAR_GIT_CLONE_OPTIONS += --depth 1
export REBAR_GIT_CLONE_OPTIONS

REBAR = rebar3

CT_NODE_NAME = emqxct@127.0.0.1

all: compile

compile: unlock
	$(REBAR) compile

clean: distclean

ct: compile
	$(REBAR) as test ct -v --readable=false --name $(CT_NODE_NAME)

eunit: compile
	$(REBAR) as test eunit

unlock:
	$(REBAR) unlock

xref:
	$(REBAR) xref

cover:
	$(REBAR) cover

distclean:
	@rm -rf _build
	@rm -f data/app.*.config data/vm.*.args rebar.lock

CUTTLEFISH_SCRIPT = _build/default/lib/cuttlefish/cuttlefish

$(CUTTLEFISH_SCRIPT):
	@${REBAR} get-deps
	@if [ ! -f cuttlefish ]; then make -C _build/default/lib/cuttlefish; fi

app.config: $(CUTTLEFISH_SCRIPT)
	$(verbose) $(CUTTLEFISH_SCRIPT) -l info -e etc/ -c etc/dgiot_tdengine.conf -i priv/dgiot_tdengine.schema -d data

## Compile-only check with the CI header stubs (same command as .github/workflows/ci.yml).
## Needs Docker. dgiot/dgiot_device are platform apps not on Hex, so the real headers
## cannot be resolved; ci/stubs only makes the sources parse -- see the CI file header.
OTP_IMAGE ?= erlang:27-slim
CI_EBIN ?= _build/ci-ebin

check-compile:
	@mkdir -p $(CI_EBIN)
	@docker run --rm -v "$(CURDIR)":/w -w /w $(OTP_IMAGE) sh -c 'erlc -I include -I ci/stubs -o $(CI_EBIN) $$(find src -name "*.erl") && echo "erlc OK: $$(ls -1 $(CI_EBIN)/*.beam | wc -l) modules compiled to $(CI_EBIN)/"'
