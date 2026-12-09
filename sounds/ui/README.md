# UI sounds

Every file here is a placeholder cut from the revolver SFX pack. To use your
own sound, overwrite the file and keep its name (any .wav works; for .ogg or
.mp3, assign it to the cue in `res://sounds/sfx.tscn` instead). Volume,
pitch spread and repeat cooldown for each cue are set in that scene too.

| File | Plays when |
|---|---|
| ui_hover.wav | Pointer moves onto an enabled button or tab |
| ui_click.wav | Any button without its own sound is pressed |
| ui_tab.wav | A Town tab is clicked |
| ui_select.wav | A Hideout menu or list entry is clicked |
| ui_denied.wav | A disabled button is clicked, or a purchase is refused |
| payment_toggle.wav | Switching "Pay with" between Favors and Money |
| purchase.wav | Ammunition bought |
| trinket_purchase.wav | Trinket bought |
| round_removed.wav | A round removed from the pouch at the Gunsmith |
| heal.wav | A Doctor treatment applied |
| contract_accepted.wav | A bounty contract taken |
| showdown_prompt.wav | The early-showdown confirmation opens |
| showdown_started.wav | The Gang Showdown begins |
| ride_out.wav | A hunt starts from the Hideout |
| reward_collected.wav | An ammunition reward picked after a bounty |

Sounds play on the `SFX` bus. Generic sounds are wired automatically inside
screens in the `ui_sfx_scope` group (Town, Hideout, reward and result
screens); combat keeps its own sounds. From code: `UiSfx.play(&"purchase")`.
