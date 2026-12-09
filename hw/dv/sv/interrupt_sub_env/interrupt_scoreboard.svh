// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class interrupt_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(interrupt_scoreboard)

  // An observed interrupt item (from m_observed_imp), together with a deadline, before which we
  // expect to see a matching prediction.
  typedef struct {
    time                    deadline;
    interrupt_base_seq_item observed;
  } timed_obs_t;

  // An predicted interrupt item (from m_pred_imp), together with a deadline, before which we expect
  // to see a matching prediction if the item's m_maybe_disabled is false, or will discard the item
  // if the flag is true.
  typedef struct {
    time                deadline;
    interrupt_pred_item predicted;
  } timed_pred_t;

  // "Unpredictability flags" for a particular interrupt line.
  typedef struct {
    bit unpredictable_assert;
    bit unpredictable_clear;
  } unpredictability_flags_t;

  // An implementation port for changes to interrupt lines that were seen by the monitor in
  // interrupt_agent
  uvm_analysis_imp_interrupt #(interrupt_base_seq_item, interrupt_scoreboard) m_observed_imp;

  // An implementation port for changes to interrupt lines that were predicted by the predictor
  uvm_analysis_imp_interrupt_pred #(interrupt_pred_item, interrupt_scoreboard) m_pred_imp;

  // An implementation port for resets seen by the agent
  uvm_analysis_imp_reset #(reset_edge_item, interrupt_scoreboard) m_reset_imp;

  // A queue of observations that have come in from m_observed_imp, together with deadlines by which
  // time we expect to have seen a matching prediction.
  local timed_obs_t m_unmatched_observations[$];

  // A queue of predictions that have come in from m_pred_imp, together with deadlines by which time
  // we expect to have seen a matching observation.
  local timed_pred_t m_unmatched_predictions[$];

  // A map from interrupt index to flags that describe whether its behaviour can be predicted. This
  // should be set (by calling set_interrupt_flags() for each interrupt) before run_phase.
  local unpredictability_flags_t m_interrupt_flags[int unsigned];

  // A handle to the coverage collector (null if coverage is not being collected). Set this with
  // set_cov().
  local interrupt_cov m_cov;

  // Configuration values (the maximum delay before a prediction, and the maximum delay before an
  // observation). Set these by calling set_delays() before build_phase.
  local time m_max_pred_delay;
  local time m_max_obs_delay;

  // A flag that shows phase_ready_to_end is waiting for the queues to empty.
  local bit m_waiting_for_idle;

  // Standard SV/UVM methods
  extern function new(string name = "", uvm_component parent = null);
  extern virtual function void do_print(uvm_printer printer);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);
  extern function void check_phase(uvm_phase phase);
  extern function void phase_ready_to_end(uvm_phase phase);

  // Set a handle to the coverage collector (for when coverage is being collected)
  extern function void set_cov(interrupt_cov cov);

  // Configure the maximum delay before a prediction to match an observation, and the maximum delay
  // before an observation to match a prediction.
  extern function void set_delays(time max_pred_delay, time max_obs_delay);

  // Set flags about whether HW can assert or clear a given interrupt unexpectedly.
  extern function void set_interrupt_flags(int unsigned idx,
                                           bit          unpredictable_assert,
                                           bit          unpredictable_clear);

  // Write method for m_observed_imp
  extern function void write_interrupt(interrupt_base_seq_item item);

  // Write method for m_pred_imp
  extern function void write_interrupt_pred(interrupt_pred_item item);

  // Write method for m_reset_imp
  extern function void write_reset(reset_edge_item item);

  // Keep track of the two unmatched queues, checking for expiring deadlines.
  extern local task check_queues();

  // Return true if this item is not something that can be predicted by the predictor
  extern local function bit is_unpredictable(interrupt_base_seq_item item);

  // Pass a matched item to the coverage collector, if there is one.
  extern local function void track_coverage(interrupt_base_seq_item item);
endclass

function interrupt_scoreboard::new(string name = "", uvm_component parent = null);
  super.new(name, parent);
endfunction

function void interrupt_scoreboard::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_array_header("m_unmatched_observations", m_unmatched_observations.size());
  foreach (m_unmatched_observations[i]) begin
    printer.print_array_header($sformatf("m_unmatched_observations[%0d]", i), 2);
    printer.print_time("deadline", m_unmatched_observations[i].deadline);
    printer.print_object("observed", m_unmatched_observations[i].observed);
    printer.print_array_footer(2);
  end
  printer.print_array_footer(m_unmatched_observations.size());

  printer.print_array_header("m_unmatched_predictions", m_unmatched_predictions.size());
  foreach (m_unmatched_predictions[i]) begin
    printer.print_array_header($sformatf("m_unmatched_predictions[%0d]", i), 2);
    printer.print_time("deadline", m_unmatched_predictions[i].deadline);
    printer.print_object("predicted", m_unmatched_predictions[i].predicted);
    printer.print_array_footer(2);
  end
  printer.print_array_footer(m_unmatched_predictions.size());

  printer.print_array_header("m_interrupt_flags", m_interrupt_flags.size());
  foreach (m_interrupt_flags[i]) begin
    printer.print_generic($sformatf("m_interrupt_flags[%0d]", i),
                          "unpredictability_flags_t",
                          2,
                          $sformatf("{unpredictable_assert: %0b, unpredictable_clear: %0b}",
                                    m_interrupt_flags[i].unpredictable_assert,
                                    m_interrupt_flags[i].unpredictable_clear));
  end
  printer.print_array_footer(m_interrupt_flags.size());

  printer.print_object("m_cov", m_cov);

  printer.print_time("m_max_pred_delay", m_max_pred_delay);
  printer.print_time("m_max_obs_delay", m_max_obs_delay);
endfunction

function void interrupt_scoreboard::build_phase(uvm_phase phase);
  super.build_phase(phase);

  m_observed_imp = new("m_observed_imp", this);
  m_pred_imp = new("m_pred_imp", this);
  m_reset_imp = new("m_reset_imp", this);

  if (m_max_pred_delay == 0) `uvm_fatal("cfg", "m_max_pred_delay has not been made positive.")
  if (m_max_obs_delay == 0) `uvm_fatal("cfg", "m_max_obs_delay has not been made positive.")
endfunction

task interrupt_scoreboard::run_phase(uvm_phase phase);
  fork
    super.run_phase(phase);
    check_queues();
  join_none
endtask

function void interrupt_scoreboard::check_phase(uvm_phase phase);
  // Check that there really isn't any unmatched observation or prediction. This should have been
  // guaranteed by objections from phase_ready_to_end, but make sure we fail if not.
  if (m_unmatched_observations.size()) begin
    `uvm_fatal("unmatched_observations",
               $sformatf({"m_unmatched_observations still had %0d items at the end of the test. ",
                          "This should have been caught by an objection in phase_ready_to_end."},
                         m_unmatched_observations.size()))
  end
  if (m_unmatched_predictions.size()) begin
    `uvm_fatal("unmatched_predictions",
               $sformatf({"m_unmatched_predictions still had %0d items at the end of the test. ",
                          "This should have been caught by an objection in phase_ready_to_end."},
                         m_unmatched_predictions.size()))
  end
endfunction

function void interrupt_scoreboard::phase_ready_to_end(uvm_phase phase);
  // The only phase that we might delay is the run_phase: we can ignore anything else
  if (!phase.is(uvm_run_phase::get())) return;

  // If there's already a task waiting to become idle, there's nothing to do here.
  if (m_waiting_for_idle) return;

  // If there are no unmatched observations or predictions, we're good to finish.
  if (m_unmatched_observations.size() == 0 && m_unmatched_predictions.size() == 0) return;

  // Spawn a task to wait until the device becomes idle after setting a flag to track the fact that
  // it's running (because the UVM callback might be called several times at the end of run_phase).
  m_waiting_for_idle = 1;
  fork begin
    phase.raise_objection(this, "Waiting for all predicted / observed interrupts to land");
    fork
      wait (m_unmatched_observations.size() == 0 &&
            m_unmatched_predictions.size() == 0);
      begin
        // Wait for 10 times the slower of the two delays
        time longest_delay, timeout;

        longest_delay = (m_max_pred_delay < m_max_obs_delay) ? m_max_obs_delay : m_max_pred_delay;
        timeout = 10 * longest_delay;

        #timeout;
        `uvm_error("phase_end_timeout",
                   $sformatf("At the end of run_phase, scoreboard still busy after %0t.",
                             timeout))
      end
    join_any
    disable fork;
    phase.drop_objection(this);

    m_waiting_for_idle = 0;
  end join_none
endfunction

function void interrupt_scoreboard::set_cov(interrupt_cov cov);
  m_cov = cov;
endfunction

function void interrupt_scoreboard::set_delays(time max_pred_delay, time max_obs_delay);
  if (max_pred_delay == 0) `uvm_fatal("cfg", "max_pred_delay must be positive.")
  if (max_obs_delay == 0) `uvm_fatal("cfg", "max_obs_delay must be positive.")

  m_max_pred_delay = max_pred_delay;
  m_max_obs_delay = max_obs_delay;
endfunction

function void interrupt_scoreboard::set_interrupt_flags(int unsigned idx,
                                                        bit          unpredictable_assert,
                                                        bit          unpredictable_clear);
  m_interrupt_flags[idx] = '{unpredictable_assert: unpredictable_assert,
                             unpredictable_clear:  unpredictable_clear};
endfunction

function void interrupt_scoreboard::write_interrupt(interrupt_base_seq_item item);
  // If this item was not possible to predict, ignore it.
  if (is_unpredictable(item)) return;

  // Has this observation already been predicted?
  foreach (m_unmatched_predictions[i]) begin
    int unsigned to_flush[$] = '{i};

    // We're only interested in a prediction relating to the same interrupt line as item
    if (item.m_idx != m_unmatched_predictions[i].predicted.m_item.m_idx) continue;

    if (!item.compare(m_unmatched_predictions[i].predicted.m_item)) begin
      // The prediction doesn't match the observation. Oh dear! Of course, it might be that the
      // prediction wasn't certain to have been enabled (and the interrupt has been enabled since).
      // If so, we can step over it. If not, this is a mismatch.
      if (m_unmatched_predictions[i].predicted.m_maybe_disabled) continue;

      `uvm_error("interrupt_mismatch",
                 $sformatf({"Observed interrupt item doesn't match a prediction.\n",
                            "Observation: %0s\n",
                            "Prediction: %0s"},
                           item.sprint(),
                           m_unmatched_predictions[i].predicted.m_item.sprint()))
    end else begin
      // We have a match. Inform the coverage collector if there is one.
      track_coverage(item);

      // Flush the match, and any previous items for the same line. In order not to have caused an
      // error, those must have been marked as potentially disabled: looks like they were indeed
      // disabled.
      //
      // Search backwards starting at i-1 and append to to_flush, so that the resulting list will be
      // in descending order and are in an order that can be deleted without affecting other items'
      // indices.
      //
      // To avoid wrapping at zero, j is the index after the item that we're looking at.
      for (int unsigned j = i; j > 0; j--) begin
        if (item.m_idx == m_unmatched_predictions[j - 1].predicted.m_item.m_idx) begin
          to_flush.push_back(j - 1);
        end
      end
    end

    // At this point, one of the following is true:
    //
    //  - We have seen a mismatch and reported an error. The to_flush queue contains just {i}
    //
    //  - We have seen a match and tracked coverage for it. The to_flush queue contains one or more
    //    items in descending order.
    //
    // (This is the same as write_interrupt_pred)
    foreach (to_flush[k]) begin
      m_unmatched_predictions.delete(to_flush[k]);
    end

    // We've seen a matching (or mis-matching) prediction and have cleared it out of
    // m_unmatched_predictions. Nothing more to do.
    return;
  end

  // Since we haven't seen any matching predictions, we need to add an unmatched observation. Push
  // it to the end of the list. Since this is the only way to add items to the list we don't have to
  // do any extra sorting to keep things in ascending order of deadline.
  m_unmatched_observations.push_back('{deadline: $time + m_max_pred_delay,
                                       observed: item});
endfunction

function void interrupt_scoreboard::write_interrupt_pred(interrupt_pred_item item);
  // If the predicted observation was not possible to predict, ignore the prediction.
  if (is_unpredictable(item.m_item)) return;

  // Has this prediction already been observed?
  foreach (m_unmatched_observations[i]) begin
    int unsigned to_flush[$] = '{i};

    // We're only interested in a observation relating to the same interrupt line as item
    if (item.m_item.m_idx != m_unmatched_observations[i].observed.m_idx) continue;

    if (!item.m_item.compare(m_unmatched_observations[i].observed)) begin
      // The observation doesn't match the prediction. Oh dear! Of course, it might be that this
      // prediction isn't certain to have been enabled. If so, we can step over it. If not, this is
      // a mismatch.
      if (item.m_maybe_disabled) continue;

      `uvm_error("interrupt_mismatch",
                 $sformatf({"Predicted interrupt item doesn't match a observation.\n",
                            "Prediction: %0s\n",
                            "Observation: %0s"},
                           item.sprint(),
                           m_unmatched_observations[i].observed.sprint()))
    end else begin
      // We have a match. Inform the coverage collector if there is one.
      track_coverage(item.m_item);

      // Flush the match, and any previous items for the same line. In order for them not to have
      // caused an error, this item must be marked as potentially disabled.
      //
      // Search backwards starting at i-1 and append to to_flush, so that the resulting list will be
      // in descending order and are in an order that can be deleted without affecting other items'
      // indices.
      //
      // To avoid wrapping at zero, j is the index after the item that we're looking at.
      for (int unsigned j = i; j > 0; j--) begin
        if (item.m_item.m_idx == m_unmatched_observations[j - 1].observed.m_idx) begin
          to_flush.push_back(j - 1);
        end
      end
    end

    // At this point, one of the following is true:
    //
    //  - We have seen a mismatch and reported an error. The to_flush queue contains just {i}
    //
    //  - We have seen a match and tracked coverage for it. The to_flush queue contains one or more
    //    items in descending order.
    //
    // (This is the same as write_interrupt)
    foreach (to_flush[k]) begin
      m_unmatched_observations.delete(to_flush[k]);
    end

    // We've seen a matching (or mis-matching) observation and have cleared it out of
    // m_unmatched_observations. Nothing more to do.
    return;
  end

  // Since we haven't seen any matching observations, we need to add an unmatched prediction. Push
  // it to the end of the list. Since this is the only way to add items to the list we don't have to
  // do any extra sorting to keep things in ascending order of deadline.
  m_unmatched_predictions.push_back('{deadline: $time + m_max_obs_delay,
                                      predicted: item});
endfunction

function void interrupt_scoreboard::write_reset(reset_edge_item item);
  // If this is the *end* of a reset, there's nothing to do.
  if (item.m_new_state) return;

  m_unmatched_observations.delete();
  m_unmatched_predictions.delete();
endfunction

task interrupt_scoreboard::check_queues();
  forever begin
    time         delay;
    int unsigned num_expired;

    foreach (m_unmatched_predictions[i]) begin
      if (m_unmatched_predictions[i].deadline < $time) begin
        num_expired++;

        // If this prediction was marked as possibly disabled, there's nothing more to do with it:
        // we can just discard it.
        if (m_unmatched_predictions[i].predicted.m_maybe_disabled) continue;

        `uvm_error("unmatched_prediction",
                   $sformatf({"Interrupt prediction did not see a matching observation ",
                              "before deadline of %0t.\n",
                              "Prediction: %0s"},
                             m_unmatched_predictions[i].deadline,
                             m_unmatched_predictions[i].predicted.convert2string()))
      end else begin
        // The prediction expires in the future. Because we keep the queues in ascending order of
        // deadline, there are no more predictions to look at. Set delay to get us one time step
        // past the deadline.
        delay = m_unmatched_predictions[i].deadline - $time + 1;
        break;
      end
    end

    // If any predictions expired, they were either provisional or have already caused an error.
    // Either way, they can be dropped now.
    repeat (num_expired) void'(m_unmatched_predictions.pop_front());

    num_expired = 0;
    foreach (m_unmatched_observations[i]) begin
      if (m_unmatched_observations[i].deadline < $time) begin
        num_expired++;
        `uvm_error("unmatched_observation",
                   $sformatf({"Interrupt observation did not see a matching prediction ",
                              "before deadline of %0t.\n",
                              "Observation: %0s"},
                             m_unmatched_observations[i].deadline,
                             m_unmatched_observations[i].observed.convert2string()))
      end else begin
        // The prediction expires in the future. Because we keep the queues in ascending order of
        // deadline, there are no more predictions to look at. Set delay to get us one time step
        // past the deadline, provided that delay isn't already smaller (because of an unmatched
        // prediction).
        time obs_delay = m_unmatched_observations[i].deadline - $time + 1;
        if (delay == 0 || delay > obs_delay) delay = obs_delay;
        break;
      end
    end

    // If any observations expired, they have already caused an error. They can be dropped now.
    repeat (num_expired) void'(m_unmatched_observations.pop_front());

    // If delay is positive, it is a length of time to wait before the next item in the queues
    // expires. If there is an empty queue, wait for it to become nonempty (this won't immediately
    // cause a deadline to expire, but lets us calculate a delay until it will).
    fork : isolation_fork begin
      fork
        begin
          if (delay == 0) wait(0); else #delay;
        end
        begin
          if (m_unmatched_observations.size()) wait(0);
          else wait(m_unmatched_observations.size() > 0);
        end
        begin
          if (m_unmatched_predictions.size()) wait(0);
          else wait(m_unmatched_predictions.size() > 0);
        end
      join_any
      disable fork;
    end join
  end
endtask

function bit interrupt_scoreboard::is_unpredictable(interrupt_base_seq_item item);
  if (!m_interrupt_flags.exists(item.m_idx)) begin
    `uvm_error("unknown_interrupt",
               $sformatf("The scoreboard has no flags describing interrupt %0d.", item.m_idx))
    return 1;
  end

  if (item.is_assertion() && m_interrupt_flags[item.m_idx].unpredictable_assert) return 1;
  if (item.is_clear() && m_interrupt_flags[item.m_idx].unpredictable_clear) return 1;
  return 0;
endfunction

function void interrupt_scoreboard::track_coverage(interrupt_base_seq_item item);
  interrupt_event_seq_item  event_item;
  interrupt_status_seq_item status_item;

  if (m_cov == null) return;

  if ($cast(event_item, item)) begin
    m_cov.sample_interrupt(event_item.m_idx, 0, 1);
  end else if ($cast(status_item, item)) begin
    m_cov.sample_interrupt(status_item.m_idx, status_item.m_state, 1);
  end else begin
    `uvm_fatal("unknown_type", "Item is not an event or status item.")
  end
endfunction
