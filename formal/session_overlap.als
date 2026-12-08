-- Requirement formalized (spec.md FR-004, using Operational Rule 3):
-- A proposed study session is saved only when its start is earlier than its end
-- and it does not overlap an existing session. Two sessions overlap when each
-- starts before the other ends. Sessions that only touch at an endpoint do not overlap.
--
-- Language: Alloy 6. Times are integers. Each session occupies the half-open
-- interval [start, end): the endpoint test in Operational Rule 3 is the
-- intersection test for that kind of interval.
--
-- Assumptions the specification does not state are listed at the end of this file.

module session_overlap

-- Operational Rule 3: "Sessions use the date and local time displayed in StudyTrack."
-- Assumption A1: those times are integers on one timeline, in minutes.
sig Session {
  -- Operational Rule 3: a study session has a start time.
  start: Int,
  -- Operational Rule 3: a study session has an end time.
  end: Int
}

-- Domain model: "A Weekly Schedule contains Study Sessions."
sig Schedule {
  -- FR-003: the saved sessions are the ones on the weekly calendar.
  sessions: set Session
}

-- Operational Rule 3: "Two sessions overlap when new.start < existing.end and existing.start < new.end on the same calendar timeline."
-- Operational Rule 3: "Sessions that only touch at their endpoints do not overlap."
-- Touching endpoints makes one of the two strict comparisons false, so this predicate is false for a back-to-back pair.
pred overlaps[a, b: Session] {
  -- "new.start < existing.end"
  a.start < b.end
  -- "existing.start < new.end"
  b.start < a.end
}

-- Operational Rule 3: "A Study Session must have a start time earlier than its end time."
-- FR-004: "If a proposed session overlaps, it must not be saved."
pred valid[s: Schedule] {
  -- Every saved session has a start earlier than its end.
  all x: s.sessions | x.start < x.end
  -- No two distinct saved sessions overlap. A session is not compared with itself.
  all disj a, b: s.sessions | not overlaps[a, b]
}

-- FR-004: "The system must check new ... study sessions against existing sessions before saving."
-- Operational Rule 3: "Conflicting new ... sessions cannot be saved."
pred add[pre, post: Schedule, proposed: Session] {
  -- The schedule already satisfies the rule before this save.
  valid[pre]
  -- Operational Rule 3: "A Study Session must have a start time earlier than its end time."
  proposed.start < proposed.end
  -- The proposal is not already one of the saved sessions.
  proposed not in pre.sessions
  -- FR-004: an overlapping proposal is not saved.
  all existing: pre.sessions | not overlaps[proposed, existing]
  -- A successful save keeps the previous sessions and adds the proposal.
  post.sessions = pre.sessions + proposed
}

-- FR-004: "The system must check ... rescheduled study sessions against existing sessions before saving."
-- Assumption A2: the interval being replaced is not treated as an existing session during the check.
pred reschedule[pre, post: Schedule, current, proposed: Session] {
  -- The schedule already satisfies the rule.
  valid[pre]
  -- AC-004: the student changes a session that is already on the calendar.
  current in pre.sessions
  -- Operational Rule 3: the new start must be earlier than the new end.
  proposed.start < proposed.end
  -- The replacement is a different session value from the one being removed.
  proposed not in pre.sessions
  -- FR-004: compare the proposal with the other saved sessions.
  all existing: pre.sessions - current | not overlaps[proposed, existing]
  -- AC-004: "the earlier 18:00 to 19:00 session no longer appears" after the new time is saved.
  post.sessions = (pre.sessions - current) + proposed
}

-- FR-004, as the property a valid schedule must guarantee.
assert savedSessionsDoNotOverlap {
  -- A schedule accepted by valid has no overlapping pair and no reversed interval.
  all s: Schedule | valid[s] implies (
    (all x: s.sessions | x.start < x.end)
    and (all disj a, b: s.sessions | not overlaps[a, b])
  )
}

-- FR-004: saving a new session must leave a schedule that still satisfies the rule.
assert addKeepsScheduleValid {
  all pre, post: Schedule, proposed: Session |
    add[pre, post, proposed] implies valid[post]
}

-- FR-004: saving a reschedule must leave a schedule that still satisfies the rule.
assert rescheduleKeepsScheduleValid {
  all pre, post: Schedule, current, proposed: Session |
    reschedule[pre, post, current, proposed] implies valid[post]
}

-- AC-005: an existing Monday session from 18:00 to 19:00, and a proposal from 18:30 to 19:30, must not be saved.
-- 18:00 = 1080, 18:30 = 1110, 19:00 = 1140, 19:30 = 1170.
assert overlapFromAC005IsRejected {
  no pre, post: Schedule, existing, proposed: Session {
    add[pre, post, proposed]
    pre.sessions = existing
    existing.start = 1080
    existing.end = 1140
    proposed.start = 1110
    proposed.end = 1170
  }
}

-- AC-006: "When the student submits a start time of 19:00 and an end time of 18:00 on the same date, ... the session is not saved."
-- 19:00 = 1140, 18:00 = 1080.
assert reversedTimeIsRejected {
  no pre, post: Schedule, proposed: Session {
    add[pre, post, proposed]
    proposed.start = 1140
    proposed.end = 1080
  }
}

-- AC-006: "Given a session exists on Monday from 18:00 to 19:00, when the student creates another session on Monday from 19:00 to 20:00, then the second session is saved without a conflict."
-- 20:00 = 1200. Expected result: an instance exists (expect 1).
run backToBackSaved {
  some pre, post: Schedule, existing, proposed: Session {
    pre.sessions = existing
    existing.start = 1080
    existing.end = 1140
    proposed.start = 1140
    proposed.end = 1200
    add[pre, post, proposed]
  }
} for 4 but 12 Int expect 1

-- AC-005. Expected result: no instance (expect 0). The proposal overlaps, so add is impossible.
run overlappingRejected {
  some pre, post: Schedule, existing, proposed: Session {
    pre.sessions = existing
    existing.start = 1080
    existing.end = 1140
    proposed.start = 1110
    proposed.end = 1170
    add[pre, post, proposed]
  }
} for 4 but 12 Int expect 0

-- AC-004: change Monday 18:00-19:00 to Monday 19:00-20:00. Expected result: an instance exists.
run rescheduleBackToBack {
  some pre, post: Schedule, current, proposed: Session {
    pre.sessions = current
    current.start = 1080
    current.end = 1140
    proposed.start = 1140
    proposed.end = 1200
    reschedule[pre, post, current, proposed]
    post.sessions = proposed
  }
} for 4 but 12 Int expect 1

-- Expected results: no counterexample for each assert (expect 0).
-- The two preservation checks use a smaller integer width so the solver can finish.
-- The scenario commands above keep 12-bit integers so 1080 through 1200 do not overflow.
check savedSessionsDoNotOverlap for 3 but 6 Int expect 0
check addKeepsScheduleValid for 3 but 6 Int expect 0
check rescheduleKeepsScheduleValid for 3 but 6 Int expect 0
check overlapFromAC005IsRejected for 4 but 12 Int expect 0
check reversedTimeIsRejected for 4 but 12 Int expect 0

-- Assumptions the specification does not state:
-- A1. Start and end are integers on a single timeline, in minutes. The examples use
--     18:00 = 1080, 18:30 = 1110, 19:00 = 1140, 19:30 = 1170, and 20:00 = 1200.
-- A2. A reschedule is checked against the other saved sessions, not against the
--     interval it replaces. The spec does not say whether a session overlaps itself.
-- A3. The conflict message, the editable form, and cancel are not represented.
--     FR-004 requires them; this model only decides whether the session is saved.
-- A4. A reschedule removes one session atom and adds another. Alloy fields are not
--     updated in place.
-- A5. Two different atoms with the same start and end overlap, so the second is
--     not saved. The spec does not discuss duplicate intervals.
-- A6. The spec leaves midnight crossing open. Any integers with start < end are
--     allowed here, including a span that would cross midnight. The architecture's
--     same-date limit is not part of this requirement.
-- A7. "On the same calendar timeline" is the one integer line. Sessions whose
--     integers do not interleave do not overlap, including sessions on different dates.
