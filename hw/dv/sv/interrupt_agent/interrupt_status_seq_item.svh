// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Item for Status interrupt state changes

class interrupt_status_seq_item extends interrupt_base_seq_item;
  `uvm_object_utils(interrupt_status_seq_item)

  // The new state of the interrupt (asserted or clear)
  bit m_state;

  extern function new(string name="");
  extern virtual function void do_print(uvm_printer printer);
  extern virtual function void do_copy(uvm_object rhs);
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
  extern virtual function string convert2string();
endclass

function interrupt_status_seq_item::new(string name="");
  super.new(name);
endfunction

function void interrupt_status_seq_item::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_field_int("m_state", m_state, 1, UVM_BIN);
endfunction

function void interrupt_status_seq_item::do_copy(uvm_object rhs);
  interrupt_status_seq_item rhs_;
  if (!$cast(rhs_, rhs)) `uvm_fatal("type", "Cannot cast RHS: wrong type?")

  super.do_copy(rhs);
  this.m_state = rhs_.m_state;
endfunction

function bit interrupt_status_seq_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  interrupt_status_seq_item rhs_;

  // Check that rhs is non-null and of the right type
  if (rhs == null || !$cast(rhs_, rhs)) return 0;

  return (super.do_compare(rhs, comparer) &
          comparer.compare_field_int("m_state", m_state, rhs_.m_state, 1));
endfunction

function string interrupt_status_seq_item::convert2string();
  return {super.convert2string(), $sformatf(", state: %0d", m_state)};
endfunction
