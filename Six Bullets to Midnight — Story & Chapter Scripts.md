# Six Bullets to Midnight

Everything has a price. Tobias Vane, a high vampire, believes anyone will trade their humanity for the right offer. The Gambler has six hours to prove him wrong.

Vane has bitten Lucille, the woman the Gambler loves, and taken her to the chapel above Dustwater. The hunter can break the curse by killing the vampire who bit her before midnight. The clock advances with the story. Players can take their time in town and in combat.

Lucille gave the Gambler her silver cross that morning. The Gunsmith works it into the blessed golden chamber, doubling direct damage against every enemy. As the Gambler rides, he uncovers Lucille's own investigation through her warning at the mission, the address on the queen of hearts and the scorched notebook Eli saved.

| Hour | Location | Boss | Temptation |
|---|---|---|---|
| 6 PM | Dustwater | Silas Rook, The Gravedigger | Fear |
| 7 PM | Mercy Springs | Sister Mercy | Compassion |
| 8 PM | Coyote Crossing | Jack Callahan, The Cardsharp | Greed |
| 9 PM | Cinder Gulch | Marshal Ezekiel Ash | Power |
| 10 PM | Hollow Creek | Abel Crowe, The Firstborn | Immortality |
| 11 PM | Dustwater Chapel | Tobias Vane, The Undertaker | Temptation |

Crowe is the hunter the Gambler could become. He bought forty years with a single decision and spent them burying everyone he loved. His warning leads straight into Vane's offer. The chapel confrontation plays once, at the start of Chapter 6. Midnight comes only after Vane falls.

## Future encounter designs

These proposals are separate from the current encounter balance.

| Boss | Combat identity | Intended encounter |
|---|---|---|
| Gravedigger | Heavy guard and telegraphed attacks | Solo |
| Sister Mercy | Healing, ally support and poison | Two patients |
| Jack Callahan | Randomized intentions revealed before the player acts, with risks and rewards | Two enforcers |
| Marshal Ash | Marks targets, commands and protects allies | Two deputies |
| Abel Crowe | Regeneration followed by an aggressive vampire phase | Solo |
| Tobias Vane | Life drain, summoning and escalating aggression | Summoned thralls |

Above 50% HP, Crowe regenerates, guards and attacks deliberately. Below 50% HP, he loses passive regeneration and attacks more aggressively.

## Scripts

### Chapter 1 | Six O'Clock

[Dustwater · The Gunsmith's Workshop](campaign/story/chapter_01_intro.tres)

~~~text
> The Gambler places a small silver cross on the anvil.
GUNSMITH: Lucille's?
GAMBLER: She gave it to me this morning.
GUNSMITH: Vane took her to the chapel. The bite won't claim her until midnight.
GAMBLER: Then he's got six hours left.
GUNSMITH: Not with ordinary iron.
> The Gunsmith works the silver into a single chamber of the revolver. It glows gold in the firelight.
GUNSMITH: Anything fired through that chamber carries her blessing. Twice the strength.
GAMBLER: Six chambers. Six hours.
GUNSMITH: Vane's got five servants between you and that chapel. Start with the Gravedigger.
GAMBLER: Tell him to leave a hole for his master.
~~~

**Start the Hunt**

### Before the showdown | Six O'Clock

[Dustwater · The Gunsmith's Workshop](campaign/story/chapter_01_before_boss.tres)

~~~text
ROOK: Dug yours this morning. Finest work I've done in years.
GAMBLER: Keep digging. You'll need another.
~~~

**Start Showdown**

### Chapter 2 | Seven O'Clock

[Mercy Springs · The Abandoned Mission](campaign/story/chapter_02_intro.tres)

~~~text
The bells rang seven times.
Nobody was pulling the rope.
Sister Mercy spent twenty years watching people die.
When the fever came, she prayed for a miracle.
Vane gave her one.
Now the patients never leave their beds, and the graves behind the mission are empty.
Lucille used to bring bread here.
She told me something was wrong.
I should have listened.
Five hours left.
~~~

**Enter the Mission**

### Before the showdown | Seven O'Clock

[Mercy Springs · The Abandoned Mission](campaign/story/chapter_02_before_boss.tres)

~~~text
MERCY: I watched children die begging God for another morning.
GAMBLER: And Vane answered?
MERCY: Someone finally did.
~~~

**Start Showdown**

### Chapter 3 | Eight O'Clock

[Coyote Crossing · The Saloon](campaign/story/chapter_03_intro.tres)

~~~text
> The bartender places a queen of hearts on the counter.
BARTENDER: Callahan left this for you.
GAMBLER: Where'd he get it?
BARTENDER: Your lady was asking questions about Vane. Found out who was bringing him fresh blood.
GAMBLER: Jack.
BARTENDER: He owed Vane more than money. Told him where to find her.
> The Gambler turns the card over. An address is written on the back.
GAMBLER: She knew.
BARTENDER: Seems she was hunting him before you were.
GAMBLER: Where's Jack?
BARTENDER: Upstairs. Still playing cards.
GAMBLER: Deal me in.
~~~

**Collect the Debt**

### Before the showdown | Eight O'Clock

[Coyote Crossing · The Saloon](campaign/story/chapter_03_before_boss.tres)

~~~text
CALLAHAN: Remember what you used to say? There's always another hand.
GAMBLER: You wagered Lucille.
CALLAHAN: I was out of chips.
GAMBLER: Then this is your last hand.
~~~

**Start Showdown**

### Chapter 4 | Nine O'Clock

[Cinder Gulch · The Burned Settlement](campaign/story/chapter_04_intro.tres)

~~~text
> A boy sits beside a ruined porch, holding a lantern.
ELI: You with the Marshal?
GAMBLER: No.
ELI: He burned everything. Said we were harboring criminals.
GAMBLER: Were you?
ELI: My pa found coffins in the mine. People who were supposed to be dead.
> The boy hands the Gambler a scorched notebook.
ELI: A lady left this with him. Said somebody needed to know.
GAMBLER: Lucille.
> Inside the notebook are the names of Vane's servants and the location of his chapel.
ELI: Can you make the Marshal go away?
GAMBLER: Yes.
ELI: Are you a lawman?
GAMBLER: Not tonight.
~~~

**Bring Down the Marshal**

### Before the showdown | Nine O'Clock

[Cinder Gulch · The Burned Settlement](campaign/story/chapter_04_before_boss.tres)

~~~text
MARSHAL: You know the penalty for murder in my town?
GAMBLER: Depends. How many people were in those houses?
MARSHAL: I kept order.
GAMBLER: You kept the ashes.
~~~

**Start Showdown**

### Chapter 5 | Ten O'Clock

[Hollow Creek · The Abandoned Cemetery](campaign/story/chapter_05_intro.tres)

~~~text
There used to be a bounty hunter named Abel Crowe.
They say he was the finest gunslinger in the territory.
Forty years ago, he went after Tobias Vane.
He never came home.
His wife waited until her hair turned grey. His children grew old and died.
Crowe hasn't aged a day.
Vane calls him the Firstborn.
Forty years of borrowed time. Forty years watching the world forget him.
I found his family's graves beneath an old cottonwood tree.
Someone had left fresh flowers on every one.
Two hours left.
I wonder if he still remembers their names.
~~~

**Enter the Cemetery**

### Before the showdown | Ten O'Clock

[Hollow Creek · The Abandoned Cemetery](campaign/story/chapter_05_before_boss.tres)

~~~text
CROWE: Another hunter. How many years has it been?
GAMBLER: Abel Crowe?
CROWE: Haven't heard that name in a long time.
GAMBLER: Your family's buried here.
CROWE: I know.
GAMBLER: Was it worth it?
CROWE: Ask me when you're dying.
GAMBLER: I'll ask you again in a minute.
~~~

**Start Showdown**

### After the showdown | Ten O'Clock

[Hollow Creek · The Abandoned Cemetery](campaign/story/chapter_05_after_boss.tres)

~~~text
> Crowe falls to his knees. His wounds no longer close.
CROWE: He'll offer you the same thing.
GAMBLER: I won't take it.
CROWE: Neither was I going to.
> Crowe looks toward the gravestones beneath the cottonwood tree.
CROWE: Forty years.
> He closes his eyes.
~~~

**Ride to Dustwater**

### Chapter 6 | Eleven O'Clock

[Dustwater · The Chapel on the Hill](campaign/story/chapter_06_intro.tres)

~~~text
> Tobias Vane stands beside an open coffin. Lucille lies inside.
VANE: Five of my servants dead. All for one woman.
GAMBLER: Move.
VANE: Your friend wanted fortune. The sister wanted salvation. The Marshal wanted power.
VANE: Tell me, Gambler. What do you want?
GAMBLER: You know what.
VANE: Then take her. Give me your life, and she walks out of here.
> Lucille opens her eyes.
LUCILLE: Don't you dare.
VANE: How disappointing. I thought you were a gambling man.
> The Gambler opens his revolver. One chamber shines gold.
GAMBLER: I am.
VANE: And what are you wagering?
GAMBLER: Your life.
~~~

**Face the Undertaker**

### Epilogue | Midnight

[Dustwater · The Chapel on the Hill](campaign/story/epilogue.tres)

~~~text
> The midnight bell begins to ring. Vane collapses. His shadow disappears beneath him.
> Lucille takes the Gambler's hand. The red fades from her eyes.
LUCILLE: You're late.
GAMBLER: Still got a few seconds.
LUCILLE: Is that my cross?
> She notices the golden chamber in his revolver.
GAMBLER: Had to make a few alterations.
LUCILLE: You owe me a new one.
GAMBLER: Put it on my tab.
> Outside the chapel, the midnight bell falls silent.
> For the first time that night, the Gambler stops counting.
~~~

**Finish Campaign**
