// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Configuration for interrupt sub-environment. To configure the environment:
//
//  - Set m_intr_enable, m_intr_state and m_intr_test to be the corresponding interrupt registers.
//
//  - Call set_vif to provide an interface for the interrupt agent.
//
//  - Set m_pred_to_observation_max_delay and m_observation_to_pred_max_delay to give the maximum
//    time between a prediction and an observation. This is related to the clock period, but also to
//    the bus.
//
//    + m_pred_to_observation_max_delay is the time between when an interrupt is predicted and when
//      it should appear. This should just be a cycle unless there's any other source of delay in
//      the block.
//
//    + m_observation_to_pred_max_delay is the time between an interrupt being seen and it getting a
//      corresponding prediction. This might be a short time if the interrupt is being asserted
//      because of something directly predicted by the main scoreboard (which should do so by
//      calling direct_set_interrupt). However, it might be longer if the assertion is caused by
//      e.g. a write to INTR_TEST. In this case, there might be several cycles between the A-channel
//      transaction that causes the interrupt and the D-channel transaction that reports back (and
//      is observed by the register callbacks).
//
//  - Call define_interrupt for each interrupt that should be tracked. It should have an index and
//    human-readable name, its type (Event or Status) and also flags that show whether the HW can
//    assert or clear the interrupt at unpredictable times.
//
//  - If this environment is being used inside one that uses intr_state.predict(...,
//    UVM_PREDICT_DIRECT) to update an interrupt then the surrounding environment will either need
//    to configure that interrupt with unpredictable_assert/unpredictable_clear or will need to call
//    the environment's direct_set_interrupt() function as well.
//
//  - To enable coverage, set m_en_cov.
//
// Note: The user shouldn't have to directly look at m_agent_cfg or m_predictor_cfg. These are not
//       local because it's an easy way for interrupt_env to pass them to sub-components.

class interrupt_env_cfg extends uvm_object;
  `uvm_object_utils(interrupt_env_cfg)

  typedef struct {
    // Is this an Event or a Status interrupt?
    interrupt_type_e interrupt_type;

    // If true, the HW might assert the interrupt at unpredictable times.
    bit              unpredictable_assert;

    // If true, the HW might clear the interrupt at unpredictable times.
    bit              unpredictable_clear;
  } interrupt_cfg_t;

  // The INTR_ENABLE register being tracked by the environment. Either set this directly or pass it
  // to the environment through uvm_config_db as "intr_enable".
  uvm_reg m_intr_enable;

  // The INTR_STATE register being tracked by the environment. Either set this directly or pass it
  // to the environment through uvm_config_db as "intr_state".
  uvm_reg m_intr_state;

  // The INTR_TEST register being tracked by the environment. Either set this directly or pass it
  // to the environment through uvm_config_db as "intr_test".
  uvm_reg m_intr_test;

  // The maximum delay after a prediction before a matching observation should happen. The
  // surrounding environment should configure this based on the clock period.
  time m_pred_to_observation_max_delay;

  // The maximum delay after an observation before a matching prediction should happen. See notes at
  // the top of this file for appropriate values.
  time m_observation_to_pred_max_delay;

  // Enable coverage collection
  bit m_en_cov;

  // A cfg object for the interrupt agent
  interrupt_agent_cfg m_agent_cfg;

  // A cfg object for the predictor
  interrupt_predictor_cfg m_predictor_cfg;

  // A map from interrupt bit index to configuration for that interrupt. This is filled in with
  // calls to define_interrupt (which have to happen before the environment build_phase). Entries
  // can be retrieved with get_interrupt_cfg().
  local interrupt_cfg_t m_interrupt_cfgs[int unsigned];

  extern function new(string name="");
  extern function void do_print(uvm_printer printer);

  // Set a virtual interface for the interrupt agent
  extern function void set_vif(virtual interrupt_if vif);

  // Define an interrupt
  //
  // This should be called for each tracked interrupt before interrupt_env::build_phase.
  //
  //   idx:                  The position of the interrupt in INTR_ENABLE / INTR_STATE and the wires
  //                         seen by the interrupt agent.
  //
  //   name:                 A human-readable name for the interrupt
  //
  //   interrupt_type:       Is this a status or an event interrupt?
  //
  //   unpredictable_assert: The HW might assert this interrupt at unpredictable times.
  //
  //   unpredictable_clear:  The HW might assert this interrupt at unpredictable times.
  extern function void define_interrupt(int unsigned     idx,
                                        string           name,
                                        interrupt_type_e interrupt_type,
                                        bit              unpredictable_assert,
                                        bit              unpredictable_clear);

  // Check whether an interrupt has been defined at the given index. If so, returns 1, writes the
  // interrupt type (event or status) to interrupt_type, and writes flags for whether assertion and
  // clear are unpredictable to unpredictable_assert and unpredictable_clear.
  extern function bit get_interrupt_cfg(int unsigned            idx,
                                        output interrupt_type_e interrupt_type,
                                        output bit              unpredictable_assert,
                                        output bit              unpredictable_clear);
endclass

function interrupt_env_cfg::new(string name="");
  super.new(name);

  m_agent_cfg = interrupt_agent_cfg::type_id::create("m_agent_cfg");
  m_predictor_cfg = interrupt_predictor_cfg::type_id::create("m_predictor_cfg");
endfunction

function void interrupt_env_cfg::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_field_int("m_en_cov", m_en_cov, 1, UVM_BIN);
  printer.print_object("m_agent_cfg", m_agent_cfg);
  printer.print_object("m_predictor_cfg", m_predictor_cfg);
  foreach (m_interrupt_cfgs[i]) begin
    printer.print_generic($sformatf("m_interrupt_cfgs[%0d]", i),
                          "interrupt_cfg_t",
                          $bits(interrupt_cfg_t),
                          $sformatf({"{interrupt_type: %0s, ",
                                     "unpredictable_assert: %0b, unpredictable_clear: %0b}"},
                                     m_interrupt_cfgs[i].interrupt_type,
                                     m_interrupt_cfgs[i].unpredictable_assert,
                                     m_interrupt_cfgs[i].unpredictable_clear));
  end
endfunction

function void interrupt_env_cfg::set_vif(virtual interrupt_if vif);
  m_agent_cfg.m_vif = vif;
endfunction

function void interrupt_env_cfg::define_interrupt(int unsigned     idx,
                                                  string           name,
                                                  interrupt_type_e interrupt_type,
                                                  bit              unpredictable_assert,
                                                  bit              unpredictable_clear);
  if (idx >= MaxNumInterrupts) begin
    `uvm_fatal("cfg",
               $sformatf({"Cannot define interrupt '%0s' at index %0d: ",
                          "MaxNumInterrupts is %0d, so that interrupt wouldn't be representable."},
                         name, idx, MaxNumInterrupts))
  end

  m_agent_cfg.define_interrupt(idx, name, interrupt_type);
  m_predictor_cfg.define_interrupt(idx, name, interrupt_type);
  m_interrupt_cfgs[idx] = '{interrupt_type:       interrupt_type,
                            unpredictable_assert: unpredictable_assert,
                            unpredictable_clear:  unpredictable_clear};
endfunction

function bit interrupt_env_cfg::get_interrupt_cfg(int unsigned            idx,
                                                  output interrupt_type_e interrupt_type,
                                                  output bit              unpredictable_assert,
                                                  output bit              unpredictable_clear);
  if (m_interrupt_cfgs.exists(idx)) begin
    interrupt_type       = m_interrupt_cfgs[idx].interrupt_type;
    unpredictable_assert = m_interrupt_cfgs[idx].unpredictable_assert;
    unpredictable_clear  = m_interrupt_cfgs[idx].unpredictable_clear;
    return 1;
  end
  return 0;
endfunction
