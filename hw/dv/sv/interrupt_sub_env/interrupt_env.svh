// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class interrupt_env extends uvm_env;
  `uvm_component_utils(interrupt_env)

  interrupt_env_cfg    m_cfg;
  interrupt_scoreboard m_scoreboard;
  interrupt_env_cov    m_cov;

  extern function new(string name="", uvm_component parent=null);
  extern function void do_print(uvm_printer printer);

  extern function void build_phase(uvm_phase phase);
  extern function void connect_phase(uvm_phase phase);
endclass : interrupt_env

function interrupt_env::new(string name=, uvm_component parent);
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

  // Configure the predictor with the registers. This locks in the interrupts that were set up by
  // calling m_cfg.define_interrupt (which should have been done before this build_phase ran).
  m_cfg.m_predictor_cfg.set_registers(m_cfg.m_intr_enable, m_cfg.m_intr_state);
endfunction

function void interrupt_env::connect_phase(uvm_phase phase);
  super.connect_phase(phase);

endfunction
