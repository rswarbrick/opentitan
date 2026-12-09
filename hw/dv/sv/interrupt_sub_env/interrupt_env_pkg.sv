// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package interrupt_env_pkg;
  import uvm_pkg::*;

  // Macro includes
  `include "uvm_macros.svh"

  `uvm_analysis_imp_decl(_interrupt)

  `include "interrupt_scoreboard.sv"
  `include "interrupt_env_cfg.sv"
  `include "interrupt_env.sv"
endpackage : interrupt_env_pkg
