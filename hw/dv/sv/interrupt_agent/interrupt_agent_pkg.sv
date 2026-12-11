// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package interrupt_agent_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  // The maximum number of interrupts that this agent currently supports. The agent uses a "max
  // footprint" approach, so interface and environment signals are sized with this many interrupts.
  //
  // Note that OpenTitan block-level environments are constrained to have at most 32 interrupts
  // (because they must fit in an INTR_STATE register). The value for this agent is larger, allowing
  // it to model e.g. a PLIC.
  parameter int unsigned MaxInterrupts = 256;

  import dv_base_agent_pkg::dv_base_agent_cfg;
  import dv_base_agent_pkg::dv_base_monitor;
  import dv_base_agent_pkg::dv_base_agent;

  import reset_agent_pkg::reset_edge_item;

  // The two different types of interrupts that are supported (see "CIP Interrupt Types" in the
  // documentation's "Comportability Definition and Specification" for the two types of interrupt).
  typedef enum bit {
    EventInterrupt = 0,
    StatusInterrupt = 1
  } interrupt_type_e;

  // Information about a particular interrupt line
  typedef struct {
    // The index of the interrupt in the signals that are being tracked. This is likely to also be
    // the bit position of the interrupt in registers like INTR_ENABLE.
    int unsigned     idx;

    // A human-readable name for the interrupt (useful for log messages!)
    string           name;

    // Is this an Event or a Status interrupt?
    interrupt_type_e interrupt_type;

  } interrupt_desc_t;

  `include "interrupt_agent_cfg.svh"
  `include "interrupt_base_seq_item.svh"
  `include "interrupt_event_seq_item.svh"
  `include "interrupt_status_seq_item.svh"
  `include "interrupt_monitor.svh"

  `include "interrupt_agent.svh"
endpackage
