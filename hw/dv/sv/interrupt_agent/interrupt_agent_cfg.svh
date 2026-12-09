// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Configuration class for interrupt_agent

class interrupt_agent_cfg extends dv_base_agent_cfg;
  `uvm_object_utils(interrupt_agent_cfg)

  virtual interrupt_if m_vif;

  // An associative array of interrupts, with their properties. The key is the index of that
  // interrupt in the pins of m_vif.
  local interrupt_desc_t m_interrupts[int unsigned];

  extern function new(string name="");
  extern function void do_print(uvm_printer printer);

  // Define an interrupt
  extern function void define_interrupt(int unsigned     idx,
                                        string           name,
                                        interrupt_type_e interrupt_type);

  // Write a queue of interrupt descriptions to the descs output argument (in ascending order of
  // index).
  //
  // Exposing the descriptions with a function like this allows m_interrupts to be local to the
  // class.
  extern function void get_descs(output interrupt_desc_t descs[$]);
endclass

function interrupt_agent_cfg::new(string name="");
  super.new(name);

  // This agent is only ever passive, so make that the default and don't request a driver.
  if_mode = dv_utils_pkg::Monitor;
  has_driver = 0;
endfunction

function void interrupt_agent_cfg::do_print(uvm_printer printer);
  super.do_print(printer);
  foreach (m_interrupts[i]) begin
    printer.print_generic($sformatf("m_interrupts[%0d]", i),
                          "interrupt_desc_t",
                          $bits(interrupt_desc_t),
                          $sformatf("{idx: %0d, name: %0s, interrupt_type: %0s}",
                                    i,
                                    m_interrupts[i].name,
                                    m_interrupts[i].interrupt_type.name()));
  end
endfunction

function void interrupt_agent_cfg::define_interrupt(int unsigned     idx,
                                                    string           name,
                                                    interrupt_type_e interrupt_type);
  if (idx >= MaxInterrupts) begin
    `uvm_fatal("config_error",
               $sformatf({"Cannot define interrupt '%0s' on line %0d: ",
                          "this index is not less than MaxInterrupts (which is %0d)."},
                         name, idx, MaxInterrupts))
  end
  if (m_interrupts.exists(idx)) begin
    `uvm_fatal("config_error",
               $sformatf({"Cannot define interrupt '%0s' on line %0d: ",
                          "there is already an interrupt there."},
                         name, idx))
  end

  m_interrupts[idx] = '{idx: idx, name: name, interrupt_type: interrupt_type};
endfunction

function void interrupt_agent_cfg::get_descs(output interrupt_desc_t descs[$]);
  foreach (m_interrupts[idx]) begin
    descs.push_back(m_interrupts[idx]);
  end
endfunction
