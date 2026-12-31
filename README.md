# Blessing Helper

A paladin addon for World of Warcraft: Forever. It shows Might, Wisdom and Kings above the heads of nearby players, so you can see who is missing a blessing and click to give it.

![The settings window](settings.png)

## What it does

- **Icons above nearby players:** gray if the blessing is missing, in color with a timer if they have it. A gold edge means you cast it.
- **Click to bless:** works on your group and on strangers, and you keep your current target.
- **Suggestions:** the blessing that suits a player's spec pulses until they have it. You can change the pick for every spec.
- **Range:** choose how far away icons show, from 1 to 40 yards, with a separate distance for cities if you want one.
- **Looks:** icon shape, size, opacity, spacing, height, timer size and colors.

Icons only show out of combat. The game doesn't let addons place icons on friendly nameplates in dungeons, raids and battlegrounds, so they won't appear there.

## Install

1. Download `BlessingHelper.zip` from the [latest release](../../releases/latest).
2. Close the game.
3. Unzip it into `World of Warcraft\_forever_\Interface\AddOns`. You should end up with `AddOns\BlessingHelper\BlessingHelper.toc`.
4. Start the game and log in on a paladin. If the addon asks for friendly nameplates, turn them on.

To update, delete the old `BlessingHelper` folder first. Your settings are kept.

## Use

Click the minimap button or type `/blessings` to open the settings. Right-click the minimap button to turn the icons on or off.

| Command | What it does |
| --- | --- |
| `/blessings` | Opens the settings |
| `/blessings on` or `off` | Shows or hides the icons |
| `/blessings minimap` | Shows or hides the minimap button |
| `/blessings status` | Explains why your target has icons or not |

## Something wrong?

Target the player, type `/blessings status`, and share what it says, along with a screenshot if something looks off.

## Credits

- Written with Claude, Anthropic's AI model.
- Text in the settings: Fira Sans, under the SIL Open Font License (see `BlessingHelper/fonts/FiraSans-license.txt`).
- The items used to check distance come from [LibRangeCheck-3.0](https://github.com/WeakAuras/LibRangeCheck-3.0), under the MIT License.

## License

[MIT](LICENSE)
