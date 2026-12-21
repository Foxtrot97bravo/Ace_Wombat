## A radio call between pilots. It carries only what the caller knew, and it
## arrives when the caller has finished saying it.
extends RefCounted

enum Kind { CONTACT, THREAT, BRACKET, BREAKING, ENGAGED, NEED_HELP, SPLASH, REGROUP, BUG_OUT, RTB, COVERING, LEAD_DOWN, ACK, MISSILE_AWAY }

var kind: int = Kind.CONTACT
## The caller's slot, its team, and who it's for (-1: the whole flight).
var from_id: int = -1
var team: int = -1
var to_id: int = -1
## When it was said, and when it's heard.
var tick: int = 0
var heard_tick: int = 0
## The contact it's about, where the caller saw it and when.
var subject: int = -1
var subject_team: int = -1
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var seen_tick: int = 0
## Bracket: the side the listener takes (1 right, -1 left), and the line the
## pair attacks along. Breaking: the direction.
var side: int = 0
var axis := Vector3.ZERO
var text: String = ""
