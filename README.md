# cc-tekkit2-storage

Icon storage screen and inventory sorter for ComputerCraft on Tekkit 2 (Minecraft 1.12.2).

## Install (same command on the base computer and on the pocket computer)

    wget run https://raw.githubusercontent.com/TheWhiteRabbit78/cc-tekkit2-storage/main/install.lua
    storage

## Update

Hold Ctrl+T to stop it, then run `storage-update` and `storage`.

## Needs

- Advanced computer with an advanced monitor (8x6 recommended), touching it or on the wired network
- Plethora manipulator with a bound introspection module, on the wired network
- Industrial Foregoing black hole units on the same wired network

## Pocket computer

Put an ender modem on the base computer and one in the advanced pocket computer. Then:
left-click takes, right-click stores, type to search, scroll with the wheel.

## Factory computer

A second computer on the same wired network:

    wget run https://raw.githubusercontent.com/TheWhiteRabbit78/cc-tekkit2-storage/main/install.lua factory
    factory

It turns spare blaze rods from MK2 condenser farms into RM furnaces and stores them in a black hole unit.
`factory setup` takes one or several furnace condensers, like `248 249 250`. `factory speed 20` is the most one MK2 can take, and it counts per condenser.
A monitor touching the computer shows everything and has buttons for goal, speed, on/off and adding condensers. For a monitor on the network: `factory monitor monitor_5`.

## Files

- `storage.lua`: the program
- `pocket.lua`: the remote for an advanced pocket computer
- `factory.lua`: the factory computer
- `icons.lua`: generated icons and palette
- `install.lua`: installer and updater
- `tools/`: icon converter and simulated tests. They need `private/bundle.png` (source textures), which is not in the repo.
