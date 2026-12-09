// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Sequence item for events from an Event interrupt

class interrupt_event_seq_item extends interrupt_base_seq_item;
  `uvm_object_utils(interrupt_event_seq_item)

  // This class has no information that isn't also present in interrupt_base_seq_item. It exists to
  // give items whose type is not a base class for interrupt_status_seq_item.

  extern function new(string name="");
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Return true if this sequence item represents the assertion of an interrupt. (In this class, it
  // always does)
  //
  // This implements a pure virtual method in interrupt_base_seq_item
  extern function bit is_assertion();

  // Return true if this sequence item represents the clearing of an interrupt. (In this class, it
  // never does)
  //
  // This implements a pure virtual method in interrupt_base_seq_item
  extern function bit is_clear();
endclass

function interrupt_event_seq_item::new(string name="");
  super.new(name);
endfunction

function bit interrupt_event_seq_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  interrupt_event_seq_item rhs_;

  // Check that rhs is non-null and of the right type
  if (rhs == null || !$cast(rhs_, rhs)) return 0;

  // If so, we match if the base sequence items match (an event item doesn't have any extra
  // information)
  return super.do_compare(rhs, comparer);
endfunction

function bit interrupt_event_seq_item::is_assertion();
  return 1;
endfunction

function bit interrupt_event_seq_item::is_clear();
  return 0;
endfunction
