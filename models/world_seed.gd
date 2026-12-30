class_name WorldSeed
extends RefCounted

## Seeds that name an Obstacles layout within a difficulty. New ones are short
## enough to read out or remember. Typed seeds can be longer.

const MIN_VALUE := 1
const MAX_VALUE := 999_999_999
const MAX_DIGITS := 9
const ROLL_MIN := 10_000
const ROLL_MAX := 99_999

## Picks a new five-digit seed, never the one just played. No digit comes twice in a
## row. Such a seed is easier to read out, and some doubled digits have other meanings.
static func roll(previous := 0) -> int:
	var next := previous
	while next == previous or _doubles_a_digit(next):
		next = randi_range(ROLL_MIN, ROLL_MAX)
	return next

static func _doubles_a_digit(value: int) -> bool:
	var digits := str(value)
	for index in range(1, digits.length()):
		if digits[index] == digits[index - 1]:
			return true
	return false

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
