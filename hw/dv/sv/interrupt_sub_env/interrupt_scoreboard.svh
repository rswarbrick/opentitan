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

  // An implementation port for changes to interrupt lines that were seen by the monitor in
  // interrupt_agent
  uvm_analysis_imp_interrupt #(interrupt_base_seq_item, interrupt_scoreboard) m_observed_imp;

  // An implementation port for changes to interrupt lines that were predicted by the predictor
  uvm_analysis_imp_interrupt_pred #(interrupt_pred_item, interrupt_scoreboard) m_pred_imp;

  // A queue of observations that have come in from m_observed_imp, together with deadlines by which
  // time we expect to have seen a matching prediction.
  local timed_obs_t m_unmatched_observations[$];

  // A queue of predictions that have come in from m_pred_imp, together with deadlines by which time
  // we expect to have seen a matching observation.
  local timed_obs_t m_unmatched_predictions[$];

  // Configuration values (the maximum delay before a prediction, and the maximum delay before an
  // observation). Set these by calling set_delays() before build_phase.
  local time m_max_pred_delay;
  local time m_max_obs_delay;

  // Standard SV/UVM methods
  extern function new(string name = "", uvm_component parent = null);
  extern virtual function void do_print(uvm_printer printer);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);

  // Configure the maximum delay before a prediction to match an observation, and the maximum delay
  // before an observation to match a prediction.
  extern function void set_delays(time max_pred_delay, time max_obs_delay);

  // Reset all the queues because the block has gone into reset
  extern function void reset();

  // Write method for m_observed_imp
  extern function void write_interrupt(interrupt_base_seq_item item);

  // Write method for m_pred_imp
  extern function void write_interrupt_pred(interrupt_pred_item item);

  // Keep track of the two unmatched queues, checking for expiring deadlines.
  extern local task check_queues();
endclass

function interrupt_scoreboard::new(string name = "", uvm_component parent = null);
  super.new(name, parent);
endfunction

function void interrupt_scoreboard::build_phase(uvm_phase phase);
  super.build_phase(phase);

  m_observed_imp = new("m_observed_imp", this);
  m_pred_imp = new("m_pred_imp", this);

  if (m_max_pred_delay == 0) `uvm_fatal("cfg", "m_max_pred_delay has not been made positive.")
  if (m_max_obs_delay == 0) `uvm_fatal("cfg", "m_max_obs_delay has not been made positive.")
endfunction

task interrupt_scoreboard::run_phase(uvm_phase phase);
  fork
    super.run_phase();
    check_queues();
  join_none
endtask

function void interrupt_scoreboard::set_delays(time max_pred_delay, time max_obs_delay);
  if (max_pred_delay == 0) `uvm_fatal("cfg", "max_pred_delay must be positive.")
  if (max_obs_delay == 0) `uvm_fatal("cfg", "max_obs_delay must be positive.")

  m_max_pred_delay = max_pred_delay;
  m_max_obs_delay = max_obs_delay;
endfunction

function void interrupt_scoreboard::write_interrupt(interrupt_base_seq_item item);
  // Has this observation already been predicted?
  foreach (m_unmatched_predictions[i]) begin
    int unsigned to_flush[$] = '{i};

    // We're only interested in a prediction relating to the same interrupt line as item
    if (item.m_idx != m_unmatched_predictions[i].predicted.m_item.m_idx) continue;

    if (!item.compare(m_unmatched_predictions[i].predicted.m_item)) begin
      // The prediction doesn't match the observation. Oh dear! Of course, it might be that the
      // prediction wasn't certain to have been enabled (and the interrupt has been enabled since).
      // If so, we can step over it. If not, this is a mismatch.
      if (m_unmatched_predictions[i].predicted.m_item.m_maybe_disabled) continue;

      `uvm_error("interrupt_mismatch",
                 $sformatf({"Observed interrupt item doesn't match a prediction.\n",
                            "Observation: %0s\n",
                            "Prediction: %0s"},
                           item.sprint(),
                           m_unmatched_predictions[i].predicted.m_item.sprint()))
      return;
    end

    // Brilliant! We have a match! Flush it, and any previous items for the same line. In order
    // not to have caused an error, those must have been marked as potentially disabled: looks
    // like they were indeed disabled.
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

    foreach (to_flush[k]) begin
      m_unmatched_predictions.delete(to_flush[k]);
    end

    // We've seen a matching prediction and have cleared it out of m_unmatched_predictions.
    // Nothing more to do.
    return;
  end

  // Since we haven't seen any matching predictions, we need to add an unmatched observation. Push
  // it to the end of the list. Since this is the only way to add items to the list we don't have to
  // do any extra sorting to keep things in ascending order of deadline.
  m_unmatched_observations.push_back('{deadline: $time + m_max_pred_delay,
                                       observed: item});
endfunction

function void interrupt_scoreboard::write_interrupt_pred(interrupt_pred_item item);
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
      return;
    end

    // Brilliant! We have a match! Flush it, and any previous items for the same line. In order
    // for them not to have caused an error, this item must be marked as potentially disabled.
    //
    // Search backwards starting at i-1 and append to to_flush, so that the resulting list will be
    // in descending order and are in an order that can be deleted without affecting other items'
    // indices.
    //
    // To avoid wrapping at zero, j is the index after the item that we're looking at.      
    for (int unsigned j = i; j > 0; j--) begin
      if (item.m_idx == m_unmatched_observations[j - 1].observed.m_idx) begin
        to_flush.push_back(j - 1);
      end
    end

    foreach (to_flush[k]) begin
      m_unmatched_observations.delete(to_flush[k]);
    end

    // We've seen a matching observation and have cleared it out of m_unmatched_observations.
    // Nothing more to do.
    return;
  end

  // Since we haven't seen any matching observations, we need to add an unmatched prediction. Push
  // it to the end of the list. Since this is the only way to add items to the list we don't have to
  // do any extra sorting to keep things in ascending order of deadline.
  m_unmatched_predictions.push_back('{deadline: $time + m_max_obs_delay,
                                      predicted: item});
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
        if (m_unmatched_predictions[i].m_item.m_maybe_disabled) continue;

        `uvm_error("unmatched_prediction",
                   $sformatf({"Interrupt prediction did not see a matching observation ",
                              "before deadline of %0t.\n",
                              "Prediction: %0s"},
                             m_unmatched_predictions[i].deadline,
                             m_unmatched_predictions[i].predicted))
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
                             m_unmatched_observations[i].observed))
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
