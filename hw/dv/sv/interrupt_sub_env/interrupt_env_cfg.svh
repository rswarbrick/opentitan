// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class interrupt_env_cfg extends uvm_object;
  `uvm_object_utils(interrupt_env_cfg)

  // The INTR_ENABLE register being tracked by the environment. Either set this directly or pass it
  // to the environment through uvm_config_db as "intr_enable".
  uvm_reg m_intr_enable;

  // The INTR_STATE register being tracked by the environment. Either set this directly or pass it
  // to the environment through uvm_config_db as "intr_state".
  uvm_reg m_intr_state;

  // A cfg object for the interrupt agent
  interrupt_agent_cfg m_agent_cfg;

  // A cfg object for the predictor
  local interrupt_predictor_cfg m_predictor_cfg;

  extern function new(string name="");
  extern function void do_print(uvm_printer printer);

  // Define an interrupt
  //
  // This should be called for each tracked interrupt before interrupt_env::build_phase.
  //
  //   idx:            The position of the interrupt in INTR_ENABLE / INTR_STATE and the wires seen
  //                   by the interrupt agent.
  //
  //   name:           A human-readable name for the interrupt
  //
  //   interrupt_type: Is this a status or an event interrupt?
  extern function void define_interrupt(int unsigned     idx,
                                        string           name,
                                        interrupt_type_e interrupt_type);
endclass

function interrupt_env_cfg::new(string name="");
  super.new(name);

  m_agent_cfg = interrupt_agent_cfg::type_id::create("m_agent_cfg");
  m_predictor_cfg = interrupt_predictor_cfg::type_id::create("m_predictor_cfg");
endfunction

function void interrupt_env_cfg::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_object("m_agent_cfg", m_agent_cfg);
  printer.print_object("m_predictor_cfg", m_predictor_cfg);
endfunction

function void interrupt_env_cfg::define_interrupt(int unsigned     idx,
                                                  string           name,
                                                  interrupt_type_e interrupt_type);
  m_agent_cfg.define_interrupt(idx, name, interrupt_type);
  m_predictor_cfg.define_interrupt(idx, interrupt_type);
endfunction
