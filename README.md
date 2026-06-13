# Tactics Prototype

A turn-based tactics game built in Godot 4. One player unit fights a dragon boss on an 8×6 grid.

## How to play

- **Move:** click a highlighted blue tile (up to 3 steps, Manhattan distance)
- **Attack:** click an adjacent enemy tile to deal 3 damage
- **End turn:** press `Enter` / `Space`

During the enemy's turn a telegraph shows the danger zone. You have a short dodge window to escape or reach the **gold parry tile** for a counter-attack.

### Enemy attacks

| Attack | Description |
|---|---|
| Plus Strike | Hits the cross around you — sidestep diagonally or parry from a corner |
| Dragon Breath | Two-sweep cone that re-aims each pass — parry on the final sweep |
| Charged Nova | Covers the whole board; scramble into the highlighted safe pocket |

## Controls (dodge window)

`W A S D` or arrow keys — each key press spends one dodge step.

## Running the project

Open the folder in **Godot 4.x** and press **F5** (or the Play button).
