// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Base sequence item for interrupt events

class interrupt_base_seq_item extends uvm_sequence_item;
  `uvm_object_utils(interrupt_base_seq_item)

  int unsigned m_idx;   // The index of the interrupt line
  string       m_name;  // The name of the interrupt

  extern function new(string name="");
  extern virtual function void do_print(uvm_printer printer);
endclass

function interrupt_base_seq_item::new(string name="");
  super.new(name);
endfunction

function void interrupt_base_seq_item::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_field_int("m_idx", m_idx, 32, UVM_DEC);
  printer.print_string("m_name", m_name);
endfunction
