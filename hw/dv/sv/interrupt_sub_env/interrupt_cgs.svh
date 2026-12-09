// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Covergroups for interrupt tracking, collected into classes. These are monitored by
// interrupt_cov.

virtual class interrupt_cg_wrap;
  pure virtual function void sample_interrupt(bit intr_state, bit intr_en);
  pure virtual function void sample_intr_test(bit intr_test, bit intr_state);
endclass

class event_interrupt_cg_wrap extends interrupt_cg_wrap;
  // event_interrupt_cg is sampled by the predictor if the event happens but is disabled
  // (intr_en=0), and by the scoreboard if it happens and is observed (intr_en=1).
  covergroup interrupt_cg(string name) with function sample(bit intr_en);
    option.per_instance = 1;
    option.name         = name;

    cp_intr_en: coverpoint intr_en;
  endgroup

  // event_interrupt_test_cg should be sampled when 1 is written to an event interrupt's INTR_TEST
  // bit. (Note that there is no information tracked in the coverpoint: the question is whether the
  // sample function was called at all)
  //
  // This is sampled by interrupt_reg_cbs::post_write.
  covergroup test_cg(string name) with function sample();
    option.per_instance = 1;
    option.name         = name;

    cp_seen: coverpoint 1'b1 { bins hit = { 1'b1 }; }
  endgroup

  function new(string name);
    interrupt_cg = new({name, "_interrupt_cg"});
    test_cg      = new({name, "_test_cg"});
  endfunction

  function void sample_interrupt(bit intr_state, bit intr_en);
    interrupt_cg.sample(intr_en);
  endfunction
  function void sample_intr_test(bit intr_test, bit intr_state);
    if (intr_test) test_cg.sample();
  endfunction
endclass

class status_interrupt_cg_wrap extends interrupt_cg_wrap;
  // status_interrupt_cg should be sampled on any change of interrupt state predicted by the
  // environment. It is sampled by the predictor if the event happens but is disabled (intr_en=0),
  // and by the scoreboard if it happens and is observed (intr_en=1).
  covergroup interrupt_cg(string name) with function sample(bit intr_state, bit intr_en);
    option.per_instance = 1;
    option.name         = name;

    cp_intr_state: coverpoint intr_state;
    cp_intr_en:    coverpoint intr_en;

    x_intr_state_en: cross cp_intr_state, cp_intr_en;
  endgroup

  // status_interrupt_test_cg should be sampled on each write to a status interrupt's INTR_TEST bit.
  // The intr_state argument gives the current value of the state (which will be changed to
  // intr_test).
  //
  // This is sampled by interrupt_reg_cbs::post_write.
  covergroup test_cg(string name) with function sample(bit intr_test, bit intr_state);
    option.per_instance = 1;
    option.name         = name;

    cp_state_before: coverpoint intr_state;
    cp_state_after:  coverpoint intr_test;

    x_before_after: cross cp_state_before, cp_state_after;
  endgroup

  function new(string name);
    interrupt_cg = new({name, "_interrupt_cg"});
    test_cg      = new({name, "_test_cg"});
  endfunction

  function void sample_interrupt(bit intr_state, bit intr_en);
    interrupt_cg.sample(intr_state, intr_en);
  endfunction
  function void sample_intr_test(bit intr_test, bit intr_state);
    test_cg.sample(intr_test, intr_state);
  endfunction
endclass
