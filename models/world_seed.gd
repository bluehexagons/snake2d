class_name WorldSeed
extends RefCounted

## Seeds that name an Obstacles layout. New ones are short enough to read out or
## remember. Longer seeds from earlier versions still build the same walls.

const MIN_VALUE := 1
const MAX_VALUE := 999_999_999
const MAX_DIGITS := 9
const ROLL_MIN := 10_000
const ROLL_MAX := 99_999

## Picks a new five-digit seed, never the one just played.
static func roll(previous := 0) -> int:
	var next := randi_range(ROLL_MIN, ROLL_MAX)
	if next != previous:
		return next
	return ROLL_MIN if next == ROLL_MAX else next + 1

## Keeps the digits from typed or pasted text, such as "Seed 48213".
static func digits_in(text: String) -> String:
	var digits := ""
	for character in text:
		if character >= "0" and character <= "9":
			digits += character
			if digits.length() == MAX_DIGITS:
				break
	return digits

## Returns 0 when the text holds no digits.
static func parse(text: String) -> int:
	var digits := digits_in(text)
	return 0 if digits.is_empty() else clampi(digits.to_int(), MIN_VALUE, MAX_VALUE)
