// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Base sequence item for interrupt events

class interrupt_event_seq_item extends interrupt_base_seq_item;
  `uvm_object_utils(interrupt_event_seq_item)

  // This class has no information that isn't also present in interrupt_base_seq_item, but is
  // defined so as not to be a bass class for interrupt_status_seq_item.

  extern function new(string name="");
endclass

function interrupt_event_seq_item::new(string name="");
  super.new(name);
endfunction
