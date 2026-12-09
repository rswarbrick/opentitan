// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// A UVM sequence item that represents a predicted change in an interrupt line, predicted by
// interrupt_predictor.

class interrupt_pred_item extends uvm_sequence_item;
  `uvm_object_utils(interrupt_pred_item)

  // If this bit is set, the predicted change in interrupt state is definite, but we aren't certain
  // that the interrupt is actually enabled (because the INTR_ENABLE register is busy).
  //
  // A change in observed interrupt should only happen if one of these predicted items appears, but
  // a predicted item with m_maybe_disabled=1 doesn't require the equivalent change to happen in the
  // observed interrupt.
  bit m_maybe_disabled;

  // The predicted change to the interrupt line, which we expect to pair up with one monitored by
  // interrupt_agent.
  interrupt_base_seq_item m_item;

  extern function new(string name="");
  extern virtual function void do_print(uvm_printer printer);
endclass

function interrupt_pred_item::new(string name="");
  super.new(name);
endfunction

function void interrupt_pred_item::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_field_int("m_maybe_disabled", m_maybe_disabled, 1, UVM_BIN);
  printer.print_object("m_item", m_item);
endfunction
