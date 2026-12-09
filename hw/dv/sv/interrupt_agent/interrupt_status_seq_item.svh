// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Base sequence item for interrupt status changes

class interrupt_status_seq_item extends interrupt_base_seq_item;
  `uvm_object_utils(interrupt_status_seq_item)

  // The new state of the interrupt (asserted or clear)
  bit m_state;

  extern function new(string name="");
  extern virtual function void do_print(uvm_printer printer);
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
endclass

function interrupt_status_seq_item::new(string name="");
  super.new(name);
endfunction

function void interrupt_status_seq_item::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_field_int("m_state", m_state, 1, UVM_BIN);
endfunction

function bit interrupt_status_seq_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  interrupt_status_seq_item rhs_;

  bit match = super.do_compare(rhs, comparer);

  if (!$cast(rhs_, rhs)) return 0;

  match &= comparer.compare_field_int("m_state", m_state, rhs_.m_state, 1);

  return match;
endfunction
