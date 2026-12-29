# MINECALC----Minecraft-for-the-TI-84-Plus-CE
![MineCalc demo (these are the videos shown in the github)](trailers%20and%20stuff/tnt.opt.png) ![MineCalc demo](trailers%20and%20stuff/reeeaall.png) ![MineCalc demo](trailers%20and%20stuff/realwater.png) ![MineCalc demo](trailers%20and%20stuff/Untitled3.gif)

As the name sugests, this is a game similar to Minecraft but instead designed to run on the TI 84 Plus CE graphing calculator. It is coded in C++ using the C/C++ TI 84 Plus CE Toolchain (CEdev) as well as some assembly. It was tested using the CEmu TI-84 Plus CE calculator emulator. This code works for the TI-84 Plus CE Python Edition as well.

So, I bet you are wondering, how close to Minecraft is this game? This game, unlike pretty much every other Minecraft game for this calculator, is fully 3D from the first person perspective. It has a render distance of 15 blocks (taxicab/Manhattan distance, so looks like a diamond), and runs at an average of 8-10 fps, although the fps can vary depending on how much open space you're looking at. Sadly, in order to prioritize speed, it runs at 1/5th resolution (but it is Minecraft, do pixels really matter? :) ). There are also 3 game modes: creative, survival, and peaceful.

The game is chunk-based instead of one fixed map — each chunk is 32x32x32 (31x31x31 usable once you account for the barrier blocks), and you can walk between up to 62x62 chunks, with each visited chunk saved to its own appvar. There's a hotbar, crafting system, furnace/smelting, inventory, nether, and a daylight cycle. There are about 50 block types (including glass, doors, beds, sandstone, cactus, and even recently water!) and 26 items, including tools/weapons (wood, stone, gold, iron, and diamond rarity pickaxes and swords), armor, buckets, and flint and steel. Also, I added water.

There are now four mobs in this game so far: sheep, pigs, zombies and piglins (in the nether). Sheep and pigs wander around and are passive; sheep drop mutton and wool when killed while pigs drop raw porkchops when killed. Zombies and piglins are hostile and they will both try to kill you. Zombies drop rotten flesh when killed, and piglins drop a gold ingot and raw porkchop when killed. 

Speaking of the nether, I added the nether. You need to build a nether portal (like in minecraft), then use flint and steel to light it. Then, you get to go into the nether! Just like Minecraft, I would not recommend trying to use a bed while in there though :). In the nether you can find: nether gold ore, piglins, netherrack, and magma blocks. 

The game is still a work in progress and I highly recommend playing with a high amount of ram. I also recommend not doing anything too insane (aka breaking every block in a chunk to see what will happen. What will happen, you might ask? 90% it works. Some times, it might refuse to save the chunk if you don't have enough ram free though). There's also currently no automatic archiving of newly-visited chunks until you exit cleanly, so if the game crashes mid-session, any chunk you entered since your last clean save/exit won't be preserved. If you are unable to run it (because it keeps quitting) I suggest archiving all of your stuff and clearing your RAM.

One more thing to mention: in the crafting screen, you have to align all of your crafting recipies to the top left corner of the crafting table because I am NOT going to make like 5 recipies for each item. You can press MODE to find the recipe for an item.

If you find a bug, please make a github issue. If you fix or know how to fix a bug, you can also make an issue. The only reasons I won't fix a bug is if it is too hard to fix or makes the game slower.

To run the game, first download TI Connect CE or visit a website like ticalc.link. If your OS is later than 5.5, you need the arTIfiCE jailbreak*. This will let you run assembly programs. Third, download the MINECALC.8xp file and the MNCFTIMG.8xv assets file from the bin folder and send both to the calculator. You NEED the asset file.

With TNT, one other thing: I have not added any gunpowder yet so craft TNT with coal in the place of gunpowder instead. Another thing with TNT, if you leave the chunk when it is exploding, don't leave the chunk when it is exploding because it won't explode and you might become very sad. 

I also have added redstone! It is a little different than in normal Minecraft, but it does work! There are pressure plates (wood+stone), redstone dust, redstone blocks, redstone torches (that look terrible), and pistons that extend up and down.

You sometimes also might need to put redstone dust between sources and powered things, unlike regular Minecraft. Doors and TNT are also redstone activated.

*arTIfiCE is not a jailbreak. It is an exploit. Everyone calls it a jailbreak though so I am.

# Controls in game:

clear --- save and exit the game. This will work from any screen.

2nd   --- move forward

alpha --- move backward

mode  --- jump / stop flying (in creative mode)

XTθN  --- open crafting menu (idk what to call the XTθN key, but it is the key below mode if that helps. I think CEdev calls it GraphVar)

del   --- mine block / attack a mob you're looking at

stat  --- place block / use a block (crafting table, furnace, door, bed, etc.) / use a held item

plus  --- move selected block in hotbar forward 1

minus --- move selected block in hotbar backward 1

math  --- toggle fast look/turn speed

arrow keys --- changing perspective/looking around.

app --- view controls

x^-1 --- In creative mode, fly upwards

x^2 --- In creative mode, fly downwards


# Controls for crafting menu:

arrow keys --- moving cursor around

2nd   --- select/move block. In creative mode if done on an empty slot, will open menu to select a block/item to add

alpha --- split block 

enter --- craft

XTθN  --- exit the inventory screen.

mode --- view crafting recipies.

Delete + Enter --- PERMANENTLY delete an item from your inventory


# Controls for the furnace menu:

arrow keys --- moving cursor around

2nd --- select block to be smelted

alpha --- select block to be used as fuel

XTθN --- exit menu. NOTE: when you exit, it takes all your items out of the furnace and resets fire thingy



One last thing: I did use generative AI (free account on Claude mostly) to help with the programming. I did most of the main logic though. It mostly just helped debug, write functions I considered boring, and converting my C code into assembly (the compiler is awesome and all, but it was also pulling shenanigans such as making a bitwise OR a function). I also used Google Gemini a bit when my free account reached its limit and also Lumo (Proton Mail's AI) when I reached my Claude limit and Gemini was hallucinating. I also used https://www.theartstory.org/ai/ a bit to help with debugging when on a Wifi with a firewall that blocked the previous options available. Yes, I know it says it is an art history AI, but I am pretty sure its just ChatGPT under the hood because it was actually very good at reading C++ code!

Another last thing: you are free to use my code for something as long as you provide a link or something AND don't just copy my entire game (aka make a Minecraft clone). This will be decided by me. I tried to add some comments in my code to make it more readable. 

Special thanks to: Sean ("the potato") for being an amazing playtester (and for making some of the textures) and my little brother for making me the diamond item image for the game. Also, special thanks to all the people who made coding C++ for the ti 84 plus ce possible at all (aka the people who made the compiler or arTIfiCE). 

Ok, you can stop reading now. The rest is just stuff I thought was cool (from a perspective of a calculator nerd) I did in my code.



In one of the renderer updates, I managed to make it over 2x faster! How you might ask? I did some fancy guessing! So... This game uses raycasting. If you don't know what that is it basically means for every pixel (or chunk of pixels in my case because I am running at a lower resolution) you send out a line and record what block you hit. Then you draw the color of that block. That is kind of slow. So what I did, is I raycasted every even column Then for every odd column, I checked if the pixel to the right was equal to the pixel to its left. If so, it just skipped drawing and drew that same color. And then I did the same thing for the rows. Pretty neat right? Yeah, I bet a solid 85% of the people reading this thought "yeah no this was a waste of my time." Anyways... That means I often only draw 1/3 of the pixels I usually draw! The only downside is textures far away sometimes look weird, but that was to be expected and an okay side effect. I also put the render code in the hardware cursor image RAM section because it was ever so slightly faster (Only 2 wait states compared to the normal 3! So fast!).
