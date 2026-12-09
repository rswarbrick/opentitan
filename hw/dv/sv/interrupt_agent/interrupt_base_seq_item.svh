// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Base sequence item for interrupt events

virtual class interrupt_base_seq_item extends uvm_sequence_item;
  int unsigned m_idx;   // The index of the interrupt line

  extern function new(string name="");
  extern virtual function void do_print(uvm_printer printer);
  extern virtual function void do_copy(uvm_object rhs);
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
  extern virtual function string convert2string();

  // Does this sequence item represent an interrupt being asserted?
  pure virtual function bit is_assertion();

  // Does this sequence item represent an interrupt being cleared?
  pure virtual function bit is_clear();
endclass

function interrupt_base_seq_item::new(string name="");
  super.new(name);
endfunction

function void interrupt_base_seq_item::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_field_int("m_idx", m_idx, 32, UVM_DEC);
endfunction

function void interrupt_base_seq_item::do_copy(uvm_object rhs);
  interrupt_base_seq_item rhs_;
  if (!$cast(rhs_, rhs)) `uvm_fatal("type", "Cannot cast RHS: wrong type?")

  super.do_copy(rhs);
  this.m_idx = rhs_.m_idx;
endfunction

function bit interrupt_base_seq_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  interrupt_base_seq_item rhs_;

  // Check that rhs is non-null and of the right type
  if (rhs == null || !$cast(rhs_, rhs)) return 0;

  return (super.do_compare(rhs, comparer) &
          comparer.compare_field_int("m_idx", m_idx, rhs_.m_idx, 32));
endfunction

function string interrupt_base_seq_item::convert2string();
  return $sformatf("idx: %0d", m_idx);
endfunction
