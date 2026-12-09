// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package interrupt_predictor_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  import interrupt_agent_pkg::interrupt_type_e;
  import interrupt_agent_pkg::EventInterrupt, interrupt_agent_pkg::StatusInterrupt;
  import interrupt_agent_pkg::interrupt_desc_t;
  import interrupt_agent_pkg::interrupt_base_seq_item;
  import interrupt_agent_pkg::interrupt_event_seq_item;
  import interrupt_agent_pkg::interrupt_status_seq_item;

  // An upper bound on the number of interrupts supported by the classes in the package.
  //
  // Since the interrupt tracking works through INTR_STATE/INTR_ENABLE/INTR_TEST registers, it
  // doesn't make sense for this to be wider than the register width.
  parameter MaxNumInterrupts = 32;

  // Utility function for printing interrupt_desc_t structs
  function static void print_interrupt_desc_t(string           name,
                                              interrupt_desc_t desc,
                                              uvm_printer      printer);
    printer.print_generic(name,
                          "interrupt_desc_t",
                          $bits(interrupt_desc_t),
                          $sformatf("{idx: %0d, name: %0s, int_type: %0s}",
                                    desc.idx, desc.name, desc.int_type.name()));
  endfunction

  // Forward-declaration needed by interrupt_regs_cbs
  typedef class interrupt_predictor;

  `include "interrupt_reg_cbs.svh"
  `include "interrupt_pred_item.svh"
  `include "interrupt_predictor_cfg.svh"
  `include "interrupt_predictor.svh"
endpackage
