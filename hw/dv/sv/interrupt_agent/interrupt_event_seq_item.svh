// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Base sequence item for interrupt events

class interrupt_event_seq_item extends interrupt_base_seq_item;
  `uvm_object_utils(interrupt_event_seq_item)

  // This class has no information that isn't also present in interrupt_base_seq_item, but is
  // defined so as not to be a bass class for interrupt_status_seq_item.

  extern function new(string name="");
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
endclass

function interrupt_event_seq_item::new(string name="");
  super.new(name);
endfunction

function bit interrupt_event_seq_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  interrupt_event_seq_item rhs_;

  bit match = super.do_compare(rhs, comparer);

  if (!$cast(rhs_, rhs)) return 0;

  return match;
endfunction
