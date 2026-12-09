// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// The interrupt sub-environment
//
// To use this:
//
//   - Configure m_cfg (see detailed notes in interrupt_env_cfg.svh).
//
//   - If the surrounding environment wishes to directly predict the state of interrupts, it should
//     call direct_set_interrupt to do so.

class interrupt_env extends uvm_env;
  `uvm_component_utils(interrupt_env)

  interrupt_env_cfg m_cfg;

  local interrupt_agent      m_agent;
  local interrupt_predictor  m_predictor;
  local interrupt_scoreboard m_scoreboard;

  // A coverage collector (constructed if m_cfg.m_en_cov is true)
  local interrupt_cov m_cov;

  // A set of register callbacks that are attached to the fields of INTR_STATE, INTR_ENABLE and
  // INTR_TEST.
  local interrupt_reg_cbs m_cbs;

  extern function new(string name, uvm_component parent);
  extern function void do_print(uvm_printer printer);

  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);

  // Directly update the state of the interrupt with the given index.
  //
  // If make_reg_prediction is true then the function will also predict the value of INTR_STATE if
  // that register is not busy.
  extern function void direct_set_interrupt(int unsigned idx, bit state, bit make_reg_prediction);
endclass

function interrupt_env::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction

function void interrupt_env::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_object("m_cfg", m_cfg);
  printer.print_object("m_scoreboard", m_scoreboard);
  printer.print_object("m_cov", m_cov);
endfunction

function void interrupt_env::build_phase(uvm_phase phase);
  super.build_phase(phase);

  // The environment/test that constructed us should have created m_cfg and either set it directly
  // in the object or passed it in through uvm_config_db.
  if (m_cfg == null && !uvm_config_db#(interrupt_env_cfg)::get(this, "", "cfg", m_cfg)) begin
    `uvm_fatal("cfg", "Failed to get interrupt_env_cfg called cfg from uvm_config_db.")
  end

  // If m_cfg doesn't already have a virtual interface, look it up in uvm_config_db (to avoid the
  // user of this sub_env having to reason about the internals of the agent).
  if (m_cfg.m_agent_cfg.m_vif == null &&
      !uvm_config_db#(virtual interrupt_if)::get(this, "", "vif", m_cfg.m_agent_cfg.m_vif)) begin
    `uvm_fatal("cfg", "Failed to get interrupt_if called vif from uvm_config_db.")
  end

  // If m_cfg doesn't have m_intr_enable, look it up in uvm_config_db
  if (m_cfg.m_intr_enable == null &&
      !uvm_config_db#(uvm_reg)::get(this, "", "intr_enable", m_cfg.m_intr_enable)) begin
    `uvm_fatal("cfg", "Failed to get uvm_reg called intr_enable from uvm_config_db.")
  end

  // If m_cfg doesn't have m_intr_state, look it up in uvm_config_db
  if (m_cfg.m_intr_state == null &&
      !uvm_config_db#(uvm_reg)::get(this, "", "intr_state", m_cfg.m_intr_state)) begin
    `uvm_fatal("cfg", "Failed to get uvm_reg called intr_state from uvm_config_db.")
  end

  // If m_cfg doesn't have m_intr_test, look it up in uvm_config_db
  if (m_cfg.m_intr_test == null &&
      !uvm_config_db#(uvm_reg)::get(this, "", "intr_test", m_cfg.m_intr_test)) begin
    `uvm_fatal("cfg", "Failed to get uvm_reg called intr_test from uvm_config_db.")
  end

  // Configure the predictor with the registers. This locks in the interrupts that were set up by
  // calling m_cfg.define_interrupt (which should have been done before this build_phase ran).
  m_cfg.m_predictor_cfg.set_registers(m_cfg.m_intr_enable, m_cfg.m_intr_state);

  // Create the agent, whose monitor will observe interrupt events happening on its interface.
  m_agent = interrupt_agent::type_id::create("m_agent", this);
  m_agent.cfg = m_cfg.m_agent_cfg;

  // If coverage collection is enabled (because m_cfg.m_en_cov is true), create a coverage collector
  // object and tell it about the interrupts
  if (m_cfg.m_en_cov) begin
    uvm_reg_field enable_fields[$];

    m_cov = interrupt_cov::type_id::create("m_cov", this);

    m_cfg.m_intr_enable.get_fields(enable_fields);
    foreach (enable_fields[i]) begin
      interrupt_type_e interrupt_type;
      bit              unpredictable_assert, unpredictable_clear;
      int unsigned     idx;

      idx = enable_fields[i].get_lsb_pos();

      // Try to get configuration for the interrupt at idx. We don't care about unpredictable_*, but
      // want to know interrupt_type.
      if (!m_cfg.get_interrupt_cfg(idx, interrupt_type,
                                   unpredictable_assert, unpredictable_clear)) begin
        // If the interrupt isn't known, tell the coverage object to track the interrupt as a Status
        // interrupt: this has more bins, so there's no risk of missing the fact we're not covering
        // the interrupt properly.
        interrupt_type = StatusInterrupt;
      end
      m_cov.define_interrupt(idx, enable_fields[i].get_name(), interrupt_type);
    end
  end

  // Create the predictor. Pass it a configuration and also m_cov (null if coverage is not enabled)
  m_predictor = interrupt_predictor::type_id::create("m_predictor", this);
  m_predictor.set_cfg(m_cfg.m_predictor_cfg);
  m_predictor.set_cov(m_cov);

  // Create the scoreboard, which will check observations from the agent and predictions from the
  // predictor.
  m_scoreboard = interrupt_scoreboard::type_id::create("m_scoreboard", this);
  m_scoreboard.set_cov(m_cov);
  m_scoreboard.set_delays(m_cfg.m_observation_to_pred_max_delay,
                          m_cfg.m_pred_to_observation_max_delay);
  for (int unsigned idx = 0; idx < MaxNumInterrupts; idx++) begin
    interrupt_type_e interrupt_type;
    bit              unpredictable_assert, unpredictable_clear;

    if (m_cfg.get_interrupt_cfg(idx, interrupt_type,
                                unpredictable_assert, unpredictable_clear)) begin
      m_scoreboard.set_interrupt_flags(idx, unpredictable_assert, unpredictable_clear);
    end
  end

  // Create register callbacks. Pass them the registers to track and the components to notify.
  m_cbs = interrupt_reg_cbs::type_id::create("m_cbs");
  m_cbs.set_regs(m_cfg.m_intr_enable, m_cfg.m_intr_state, m_cfg.m_intr_test);
  m_cbs.link_components(m_predictor, m_cov);
endfunction

function void interrupt_env::connect_phase(uvm_phase phase);
  super.connect_phase(phase);

  m_agent.m_analysis_port.connect(m_scoreboard.m_observed_imp);
  m_predictor.m_analysis_port.connect(m_scoreboard.m_pred_imp);

  m_agent.m_reset_analysis_port.connect(m_scoreboard.m_reset_imp);
  m_agent.m_reset_analysis_port.connect(m_predictor.m_reset_imp);
endfunction

function void interrupt_env::direct_set_interrupt(int unsigned idx,
                                                  bit          state,
                                                  bit          make_reg_prediction);
  m_predictor.set_interrupt_state(idx, state);
  if (make_reg_prediction) begin
    interrupt_predictor_cfg::interrupt_desc_t desc;

    // Extract information about the interrupt. This won't fail because we know the interrupt is
    // being tracked (otherwise the call to set_interrupt_state above would have failed). Getting
    // this from the predictor config allows us to get hold of desc.state_field.
    desc = m_cfg.m_predictor_cfg.get_interrupt(idx);

    if (!desc.state_field.get_parent().is_busy()) begin
      if (!desc.state_field.predict(state)) begin
        `uvm_error("failed_predict",
                   $sformatf("Failed to predict value of '%0s'.", desc.state_field.get_full_name()))
      end
    end
  end
endfunction
