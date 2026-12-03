# Wizard of Wor (Atari 5200) -- FujiNet two-player netplay.
#
#   make                 the netplay image (build/wow_net.a52), SRV_HOST/SRV_PORT
#   make reloc           every reference into the moved blocks is relocated
#   make mirror          the relocated 16K plays frame-equal to the original,
#                        with no read of the arena or the claim (MAME)
#   make verify-org      the relocated game as a flat 32K on the FujiNet cart
#                        plays frame-equal to the original too
#   make profile         M0: the stock game's contexts, timing and RAM map
#   make hook            local-only build + patch audit + cart rules
#   make run-hook        the local-only build in a MAME window
#   make det             determinism A/B: fuzz inputs; B adds dropped frames
#                        and jitter; every tick's whole-state checksum must
#                        match; the det-neg builds must fail
#   make lag             the interception proof: inputs answered d ticks late
#   make lobby           the relay's FujiNet Lobby registration, against a mock
#   make rig             2 x fujinet-pc + relay + 2 x MAME, 300 s, cart guard
#   make m4              desync injection -> detect -> push -> recover
#   make peerleft        the opponent walks out, both notice-screen branches
#   make fullgame        a game through the Worluk and the Wizard to GAME
#                        OVER, both BIOSes
#   make play            two playable consoles side by side on this machine
#   make ladder          every gate, in order
#   make relay           the C relay (server/c)

SRV_HOST    ?= fujinet.online
SRV_PORT    ?= 9804
GAME_APPKEY ?= 44
RIG_PORT    ?= 9896
BUILD       := build
CA65        ?= ca65
LD65        ?= ld65
PY          ?= python3
ROM16       := $(BUILD)/wow16.bin

SRCS := src/main.s src/hooks.s src/defs.inc src/vars.inc src/wow.cfg \
        src/ui/text.s src/netcode/mailbox.s src/netcode/session.s src/netcode/pump.s \
        src/netcode/lockstep.s src/netcode/resync.s src/netcode/image.inc \
        tools/patches.py tools/relocmap.py tools/build_rom.py tools/check_patch.py \
        tools/checkrom.py tools/m6502dis.py

.PHONY: all reloc mirror verify-org hook run-hook profile relay clean FORCE det lag keys shots \
        rig lobby m4 peerleft fullgame play ladder wan
all: $(BUILD)/wow_net.a52

$(BUILD):
	mkdir -p $@

# The original, found in rom/ by its SHA-1 (any file name).
$(ROM16): tools/romfile.py | $(BUILD)
	$(PY) tools/romfile.py $@

# The server endpoint is baked in; regenerate only when it changes.
$(BUILD)/srv_endpoint.inc: FORCE | $(BUILD)
	@printf 'SRV_SPEC:       .byte "N:TCP://%s:%s/", 0\n' "$(SRV_HOST)" "$(SRV_PORT)" > $@.tmp
	@cmp -s $@.tmp $@ || mv $@.tmp $@
	@rm -f $@.tmp
$(BUILD)/rig_endpoint.inc: FORCE | $(BUILD)
	@printf 'SRV_SPEC:       .byte "N:TCP://127.0.0.1:%s/", 0\n' "$(RIG_PORT)" > $@.tmp
	@cmp -s $@.tmp $@ || mv $@.tmp $@
	@rm -f $@.tmp
$(BUILD)/rig_dead_endpoint.inc: | $(BUILD)
	@printf 'SRV_SPEC:       .byte "N:TCP://127.0.0.1:9/", 0\n' > $@
FORCE:

# build/<name>.a52 from the netcode assembled with that variant's flags
# $(call variant,name,endpoint,flags,patch-skip)
define variant
$(BUILD)/$(1).flags: FORCE | $(BUILD)
	@echo '$(2) $(3) $(4)' > $$@.tmp
	@cmp -s $$@.tmp $$@ || mv $$@.tmp $$@
	@rm -f $$@.tmp
$(BUILD)/$(1).net: $(SRCS) $(BUILD)/$(1).flags $(BUILD)/srv_endpoint.inc $(BUILD)/rig_endpoint.inc $(BUILD)/rig_dead_endpoint.inc
	@mkdir -p $(BUILD)/$(1).d
	@cp $(2) $(BUILD)/$(1).d/srv_endpoint.inc
	$(CA65) -g -I src -I $(BUILD)/$(1).d -D GAME_APPKEY=$(GAME_APPKEY) $(3) -o $(BUILD)/$(1).o src/main.s
	$(LD65) -C src/wow.cfg -o $$@ -Ln $(BUILD)/$(1).lbl -m $(BUILD)/$(1).map $(BUILD)/$(1).o
$(BUILD)/$(1).a52: $(BUILD)/$(1).net $(ROM16)
	PATCH_SKIP=$(4) $(PY) tools/build_rom.py $(ROM16) $$< $(BUILD)/$(1).lbl $(BUILD)/$(1).map $$@
	$(PY) tools/check_patch.py $(ROM16) $$@
	$(PY) tools/checkrom.py $$@ $(BUILD)/$(1).map $(BUILD)/$(1).lbl
endef

EP  := $(BUILD)/srv_endpoint.inc
REP := $(BUILD)/rig_endpoint.inc
DEP := $(BUILD)/rig_dead_endpoint.inc
$(eval $(call variant,wow_net,$(EP),-D BUILD_KIND=1))
$(eval $(call variant,wow_hook,$(EP),-D BUILD_KIND=0))
$(eval $(call variant,wow_solo,$(EP),-D BUILD_KIND=2 -D SOLO_DELAY=0))
$(eval $(call variant,wow_rig1,$(DEP),-D BUILD_KIND=1 -D FUZZ=1 -D GUEST_SEED=17))
$(eval $(call variant,wow_rig2,$(REP),-D BUILD_KIND=1 -D FUZZ=1 -D AUTO_JOIN=1 -D GUEST_SEED=34))
$(eval $(call variant,wow_play,$(REP),-D BUILD_KIND=1))
$(eval $(call variant,wow_full1,$(DEP),-D BUILD_KIND=1 -D FUZZ=1 -D QUICKGAME=1 -D GUEST_SEED=17))
$(eval $(call variant,wow_full2,$(REP),-D BUILD_KIND=1 -D FUZZ=1 -D QUICKGAME=1 -D AUTO_JOIN=1 -D GUEST_SEED=34))
$(eval $(call variant,wow_keys,$(EP),-D BUILD_KIND=2 -D SOLO_DELAY=2 -D FUZZ=1 -D KEYTEST=1))
$(eval $(call variant,wow_lag0,$(EP),-D BUILD_KIND=2 -D SOLO_DELAY=0))
$(eval $(call variant,wow_lag,$(EP),-D BUILD_KIND=2 -D SOLO_DELAY=14))
$(eval $(call variant,wow_detA,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D QUICKGAME=1))
$(eval $(call variant,wow_detB,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D QUICKGAME=1 -D STALL_N=9 -D JITTER=1))
$(eval $(call variant,wow_detBj,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D QUICKGAME=1 -D JITTER=1))
$(eval $(call variant,wow_detBs,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D QUICKGAME=1 -D STALL_N=9))
# det-neg: each must fail the det gate. The game's own clock (the BIOS's
# RTCLOK, which runs on in dropped frames); the interrupts' sim work while
# main is not parked
CLK_SKIP := $(shell $(PY) -c "import sys; sys.path.insert(0,'tools'); import patches; print(','.join('%X' % p[0] for p in patches.RTCLOK))")
$(eval $(call variant,wow_detNclk,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D QUICKGAME=1 -D STALL_N=9 -D JITTER=1,$(CLK_SKIP)))
$(eval $(call variant,wow_detNpark,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D QUICKGAME=1 -D STALL_N=9 -D JITTER=1 -D NEG_PARK=1))

reloc: $(ROM16)
	$(PY) tools/relocmap.py $(ROM16)

# the relocated 16K against the original, in MAME's own one-chip slot:
# the same RAM every 8 frames (moved pointers excepted), no arena reads
MIRROR_FRAMES ?= 30000
mirror: $(ROM16)
	$(PY) tools/build_rom.py --mirror $(ROM16) $(BUILD)/wow16m.bin
	cp $(ROM16) $(BUILD)/wow16s.bin
	CARTSLOT=std FUZZ_CHEAT=30 MIR_OUT=$(abspath $(BUILD)/mir_s.ram) MIR_LOG=$(abspath $(BUILD)/mir_s.log) \
	    MIR_FRAMES=$(MIRROR_FRAMES) SECS=1200 emu/run.sh $(BUILD)/wow16s.bin mirror >/dev/null 2>&1
	CARTSLOT=std FUZZ_CHEAT=30 MIR_OUT=$(abspath $(BUILD)/mir_m.ram) MIR_LOG=$(abspath $(BUILD)/mir_m.log) \
	    MIR_FRAMES=$(MIRROR_FRAMES) SECS=1200 emu/run.sh $(BUILD)/wow16m.bin mirror >/dev/null 2>&1
	$(PY) tools/mirror_check.py $(BUILD)/mir_s.ram $(BUILD)/mir_m.ram $(BUILD)/mir_m.log

# the relocated game as a flat, unclaimed 32K on the FujiNet cart slot
verify-org: $(ROM16)
	$(PY) tools/build_rom.py --org $(ROM16) $(BUILD)/org32.a52
	cp $(ROM16) $(BUILD)/wow16s.bin
	CARTSLOT=std MIR_OUT=$(abspath $(BUILD)/org_s.ram) MIR_LOG=$(abspath $(BUILD)/org_s.log) \
	    MIR_FRAMES=12000 SECS=600 emu/run.sh $(BUILD)/wow16s.bin mirror >/dev/null 2>&1
	MIR_OUT=$(abspath $(BUILD)/org_o.ram) MIR_LOG=$(abspath $(BUILD)/org_o.log) \
	    MIR_FRAMES=12000 SECS=600 emu/run.sh $(BUILD)/org32.a52 mirror >/dev/null 2>&1
	$(PY) tools/mirror_check.py $(BUILD)/org_s.ram $(BUILD)/org_o.ram $(BUILD)/org_o.log

profile: $(ROM16)
	$(PY) tools/build_rom.py --mirror $(ROM16) $(BUILD)/wow16m.bin
	CARTSLOT=std PROF_ROM=$(abspath $(BUILD)/wow16m.bin) PROF_FRAMES=108000 SECS=2400 \
	    emu/run.sh $(BUILD)/wow16m.bin profile > $(BUILD)/prof.txt

hook: $(BUILD)/wow_hook.a52

run-hook: $(BUILD)/wow_hook.a52
	emu/run.sh $<

det: $(BUILD)/wow_detA.a52 $(BUILD)/wow_detB.a52 $(BUILD)/wow_detNclk.a52 $(BUILD)/wow_detNpark.a52
	test/run_det.sh
	DET_B=detNclk DET_EXPECT=fail test/run_det.sh
	DET_B=detNpark DET_EXPECT=fail test/run_det.sh

lag: $(BUILD)/wow_lag0.a52 $(BUILD)/wow_lag.a52
	test/run_lag.sh

keys: $(BUILD)/wow_keys.a52
	test/run_keys.sh

relay:
	$(MAKE) -C server/c

lobby: relay
	$(PY) tools/test_lobby_pub.py

rig: $(BUILD)/wow_rig1.a52 $(BUILD)/wow_rig2.a52 relay
	RIG_GUARD=1 RIG_SECS=300 RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) test/run_rig.sh

m4: $(BUILD)/wow_rig1.a52 $(BUILD)/wow_rig2.a52 relay
	RIG_SECS=150 RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) RIG_MODE=m4 test/run_rig.sh

peerleft: $(BUILD)/wow_rig1.a52 $(BUILD)/wow_rig2.a52 relay
	RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) RIG_MODE=peerleft LEAVE_MODE=clean test/run_rig.sh
	RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) RIG_MODE=peerleft LEAVE_MODE=timeout test/run_rig.sh

fullgame: $(BUILD)/wow_full1.a52 $(BUILD)/wow_full2.a52 relay
	RIG=$(BUILD)/rigfull IMG1=$(abspath $(BUILD)/wow_full1.a52) IMG2=$(abspath $(BUILD)/wow_full2.a52) \
	    RIG_SECS=600 RIG_MODE=full RIG_GUARD=1 SYSTEM=a5200 \
	    RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) test/run_rig.sh
	RIG=$(BUILD)/rigfulla IMG1=$(abspath $(BUILD)/wow_full1.a52) IMG2=$(abspath $(BUILD)/wow_full2.a52) \
	    RIG_SECS=600 RIG_MODE=full RIG_GUARD=1 SYSTEM=a5200a \
	    RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) test/run_rig.sh

# the rig over an internet-like path to the relay (netem: about a 50 ms
# round trip with jitter): both consoles must hold 60 ticks/s (WAN_MIN_RATE
# after the first 20 s) with at most WAN_MAX_DROP dropped frames a minute.
# WAN_DELAY is the input delay the relay hands out; FNPC_DIST picks the
# fujinet-pc build (with or without fujinet-firmware #2568, TCP_NODELAY).
# Needs sch_netem loaded (sudo modprobe sch_netem).
WAN_NETEM    ?= delay 25ms 4ms distribution normal
WAN_DELAY    ?= 10
WAN_MIN_RATE ?= 59.5
WAN_MAX_DROP ?= 1
WAN_RIG      ?= $(BUILD)/rigwan
wan: $(BUILD)/wow_rig1.a52 $(BUILD)/wow_rig2.a52 relay
	RIG=$(abspath $(WAN_RIG)) RIG_MODE=rate RIG_SECS=180 RIG_NETEM="$(WAN_NETEM)" \
	    DELAY=$(WAN_DELAY) WAN_MIN_RATE=$(WAN_MIN_RATE) WAN_MAX_DROP=$(WAN_MAX_DROP) \
	    RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) test/run_rig.sh

# the README's screenshots (docs/screenshots from build/rigshot)
shots: $(BUILD)/wow_rig1.a52 $(BUILD)/wow_rig2.a52 relay
	RIG=$(abspath $(BUILD)/rigshot) RIG_MODE=peerleft LEAVE_MODE=clean RIG_SECS=150 LEAVE_SECS=100 \
	    SHOT_SES=1 SHOT_TICKS=1500,3000,5000 RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) test/run_rig.sh
	mkdir -p docs/screenshots
	cp $(BUILD)/rigshot/snap1/session3.png docs/screenshots/lobby.png
	cp $(BUILD)/rigshot/snap2/session4.png docs/screenshots/matched.png
	cp $(BUILD)/rigshot/snap1/shot03000.png docs/screenshots/host-tick3000.png
	cp $(BUILD)/rigshot/snap2/shot03000.png docs/screenshots/guest-tick3000.png
	cp $(BUILD)/rigshot/snap1/a5200/0000.png docs/screenshots/opponent-left.png

play: $(BUILD)/wow_play.a52 relay
	RIG_PORT=$(RIG_PORT) tools/play_local.sh

ladder: reloc mirror verify-org hook det lag keys lobby rig m4 peerleft fullgame

clean:
	rm -rf $(BUILD)
