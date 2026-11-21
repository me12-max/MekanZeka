import 'package:flutter/material.dart';

import '../foundation/colors.dart';
import '../foundation/icons.dart';

/// Agent lifecycle states — drives Agent Activity, status bar, thread headers.
enum MekanAgentState {
  idle,
  thinking,
  planning,
  executing,
  waitingApproval,
  verifying,
  completed,
  failed,
  cancelled,
}

/// Task lifecycle states — TaskGraph, task list, approval queues.
enum MekanTaskState {
  queued,
  ready,
  running,
  blocked,
  completed,
  failed,
  cancelled,
}

/// MekanZeka Semantic — Agent & Task State Tokens
///
/// Visual principle:
///   "Color communicates state; it does not decorate the interface."
///
/// Default UI uses **icon + subtle tint**.
/// Full-saturation color is reserved for:
///   - state badges
///   - critical status indicators
///   - active-agent pulse
abstract final class MekanAgent {
  static const Color idle = MekanColorPrimitives.neutral600;
  static const Color thinking = MekanColorPrimitives.accent400;
  static const Color planning = MekanColorPrimitives.blue400;
  static const Color executing = MekanColorPrimitives.teal400;
  static const Color waitingApproval = MekanColorPrimitives.amber400;
  static const Color verifying = MekanColorPrimitives.cyan400;
  static const Color completed = MekanColorPrimitives.green400;
  static const Color failed = MekanColorPrimitives.red400;
  static const Color cancelled = MekanColorPrimitives.neutral600;

  static Color colorOf(MekanAgentState state) {
    switch (state) {
      case MekanAgentState.idle:
        return idle;
      case MekanAgentState.thinking:
        return thinking;
      case MekanAgentState.planning:
        return planning;
      case MekanAgentState.executing:
        return executing;
      case MekanAgentState.waitingApproval:
        return waitingApproval;
      case MekanAgentState.verifying:
        return verifying;
      case MekanAgentState.completed:
        return completed;
      case MekanAgentState.failed:
        return failed;
      case MekanAgentState.cancelled:
        return cancelled;
    }
  }

  /// Subtle tint for row/card backgrounds (low alpha — does not decorate).
  static Color tintOf(MekanAgentState state) =>
      MekanColorPrimitives.withAlpha(colorOf(state), 0.10);

  static Color containerOf(MekanAgentState state) =>
      MekanColorPrimitives.withAlpha(colorOf(state), 0.14);

  static String labelOf(MekanAgentState state) {
    switch (state) {
      case MekanAgentState.idle:
        return 'Idle';
      case MekanAgentState.thinking:
        return 'Thinking';
      case MekanAgentState.planning:
        return 'Planning';
      case MekanAgentState.executing:
        return 'Executing';
      case MekanAgentState.waitingApproval:
        return 'Waiting for approval';
      case MekanAgentState.verifying:
        return 'Verifying';
      case MekanAgentState.completed:
        return 'Completed';
      case MekanAgentState.failed:
        return 'Failed';
      case MekanAgentState.cancelled:
        return 'Cancelled';
    }
  }

  /// Semantic icon — primary signal; color is secondary.
  static IconData iconOf(MekanAgentState state) {
    switch (state) {
      case MekanAgentState.idle:
        return MekanIcons.pending;
      case MekanAgentState.thinking:
        return MekanIcons.ai;
      case MekanAgentState.planning:
        return MekanIcons.workflow;
      case MekanAgentState.executing:
        return MekanIcons.running;
      case MekanAgentState.waitingApproval:
        return MekanIcons.approval;
      case MekanAgentState.verifying:
        return MekanIcons.info;
      case MekanAgentState.completed:
        return MekanIcons.success;
      case MekanAgentState.failed:
        return MekanIcons.error;
      case MekanAgentState.cancelled:
        return MekanIcons.cancelled;
    }
  }
}

abstract final class MekanTask {
  static const Color queued = MekanColorPrimitives.neutral600;
  static const Color ready = MekanColorPrimitives.blue400;
  static const Color running = MekanColorPrimitives.teal400;
  static const Color blocked = MekanColorPrimitives.amber400;
  static const Color completed = MekanColorPrimitives.green400;
  static const Color failed = MekanColorPrimitives.red400;
  static const Color cancelled = MekanColorPrimitives.neutral600;

  static Color colorOf(MekanTaskState state) {
    switch (state) {
      case MekanTaskState.queued:
        return queued;
      case MekanTaskState.ready:
        return ready;
      case MekanTaskState.running:
        return running;
      case MekanTaskState.blocked:
        return blocked;
      case MekanTaskState.completed:
        return completed;
      case MekanTaskState.failed:
        return failed;
      case MekanTaskState.cancelled:
        return cancelled;
    }
  }

  static Color tintOf(MekanTaskState state) =>
      MekanColorPrimitives.withAlpha(colorOf(state), 0.10);

  static Color containerOf(MekanTaskState state) =>
      MekanColorPrimitives.withAlpha(colorOf(state), 0.14);

  static String labelOf(MekanTaskState state) {
    switch (state) {
      case MekanTaskState.queued:
        return 'Queued';
      case MekanTaskState.ready:
        return 'Ready';
      case MekanTaskState.running:
        return 'Running';
      case MekanTaskState.blocked:
        return 'Blocked';
      case MekanTaskState.completed:
        return 'Completed';
      case MekanTaskState.failed:
        return 'Failed';
      case MekanTaskState.cancelled:
        return 'Cancelled';
    }
  }

  static IconData iconOf(MekanTaskState state) {
    switch (state) {
      case MekanTaskState.queued:
        return MekanIcons.pending;
      case MekanTaskState.ready:
        return MekanIcons.task;
      case MekanTaskState.running:
        return MekanIcons.running;
      case MekanTaskState.blocked:
        return MekanIcons.blocked;
      case MekanTaskState.completed:
        return MekanIcons.success;
      case MekanTaskState.failed:
        return MekanIcons.error;
      case MekanTaskState.cancelled:
        return MekanIcons.cancelled;
    }
  }
}

abstract final class MekanApproval {
  static const Color pending = MekanColorPrimitives.amber400;
  static const Color approved = MekanColorPrimitives.green400;
  static const Color rejected = MekanColorPrimitives.red400;
  static const Color expired = MekanColorPrimitives.neutral600;

  static IconData get pendingIcon => MekanIcons.approval;
  static IconData get approvedIcon => MekanIcons.success;
  static IconData get rejectedIcon => MekanIcons.error;
}
