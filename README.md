# A Simple Snake Game

Eat food, grow, and beat your high score. Pick a mode from the main menu to start playing.
The snake waits for your first direction before it moves.

**[Play in your browser](https://bluehexagons.github.io/snake2d/)** · **[Download for Windows or Linux](https://github.com/bluehexagons/snake2d/releases/latest)**

## Game modes

- **Classic** starts with an open board. Avoid the edges and your own body.
- **Pitfall** adds a pit every third meal when there’s room.
- **Obstacles** builds a new wall layout each time. After a round you can retry the same layout or try a new one.

**World size** on the main menu applies to every mode. The game remembers it:

- **Small** is 15 by 12 cells, for shorter and tighter rounds.
- **Normal** is 23 by 18 cells.
- **Large** is 33 by 26 cells, with room for a much longer snake.

Open **Difficulty and layout** under Obstacles to change the walls. The game
remembers the difficulty you pick:

- **Easy** has a few short, straight walls with plenty of space between them.
- **Normal** adds more walls, some corners, and long walls with gaps to pass through.
- **Hard** fills more of the board, with steps, pockets and long winding walls.
- **Expert** builds rooms and halls joined by doorways.

Walls and the space between them follow the world size, so each difficulty stays
about as hard for its world.

**Shuffle** through the previews, or type a seed from a friend. You get the same
layout when the world size, the difficulty and the seed all match. The pause and
results screens show them.

The game saves your top 100 scores for each mode, Obstacles difficulty and world
size, including rounds you end early or leave by closing the game. The main menu shows the best one, and **High Scores** lists them all. With a keyboard or controller, focus the list and press Up or Down to scroll.

## Controls

| Input | Steer or navigate | Select | Pause or go back |
| --- | --- | --- | --- |
| Keyboard | Arrow keys or WASD | Enter. Space also selects outside a round. | Space, Esc, or P to pause or resume. Esc to go back. |
| Gamepad | D-pad or left stick | A | Start or B to pause or resume. B to go back. |
| Mouse | Click or drag to steer | Click | Use the on-screen Pause or Back button. |
| Touch | Tap or swipe to steer | Tap | Use the on-screen Pause or Back button. |

The game pauses when its window loses focus or the controller you’re using
disconnects. Select **Resume** when you’re ready. The snake waits a moment, or
until you steer.

## Options

Open Options from the main menu or while paused. Adjust overall effects volume or mix movement, food pickups, collisions, and
menu sounds separately. Set a cue to 0% to silence it, or turn **Sound** off to
mute the game. Options also lets you switch to fullscreen or hide the grid.
**Alt+Enter** toggles fullscreen from any screen.
**Reduced Motion** skips menu fades and keeps the whole board in view. In the
desktop download, **30 FPS Limit** reduces rendering work while the snake is
moving. The snake keeps the same speed.

## Credits and AI disclosure

Created by bluehexagons as a Godot learning project for agentic development, originally with Copilot. Development now uses AI coding agents on [Basaltwater](https://github.com/bluehexagons/basaltwater). The agents have helped implement and test the game and revise in-game text.

Game source is available under the [Apache 2.0 license](LICENSE). The [Averia Sans Libre font license](AveriaSansLibre-Regular%20OFL.txt) credits Dan Sayers.

## For developers

See the [contributor guide](CONTRIBUTING.md) for setup and tests and the
[Godot learning path](docs/learning-path.md) for a tour of the code.
