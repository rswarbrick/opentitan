// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package interrupt_env_pkg;
  import uvm_pkg::*;

  // Macro includes
  `include "uvm_macros.svh"

  import interrupt_agent_pkg::interrupt_type_e;
  import interrupt_agent_pkg::EventInterrupt, interrupt_agent_pkg::StatusInterrupt;
  import interrupt_agent_pkg::interrupt_base_seq_item;
  import interrupt_agent_pkg::interrupt_event_seq_item;
  import interrupt_agent_pkg::interrupt_status_seq_item;
  import interrupt_agent_pkg::interrupt_agent_cfg;
  import interrupt_agent_pkg::interrupt_agent;

  import reset_agent_pkg::reset_edge_item;

  // An upper bound on the number of interrupts supported by the classes in the package.
  //
  // Since the interrupt tracking works through INTR_STATE/INTR_ENABLE/INTR_TEST registers, it
  // doesn't make sense for this to be wider than the register width.
  parameter MaxNumInterrupts = 32;

  // Forward-declaration needed by interrupt_reg_cbs
  typedef class interrupt_predictor;

  // Declarations for implementation ports used by the scoreboard and predictor
  `uvm_analysis_imp_decl(_interrupt)
  `uvm_analysis_imp_decl(_interrupt_pred)
  `uvm_analysis_imp_decl(_reset)

  `include "interrupt_cgs.svh"
  `include "interrupt_cov.svh"

  `include "interrupt_reg_cbs.svh"
  `include "interrupt_pred_item.svh"
  `include "interrupt_predictor_cfg.svh"
  `include "interrupt_predictor.svh"

  `include "interrupt_scoreboard.svh"

  `include "interrupt_env_cfg.svh"
  `include "interrupt_env.svh"
endpackage
