# Puppy Dalgona

English | [한국어](README.ko.md)

<p align="center">
  <a href="https://github.com/wj2kim/puppy-dalgona/releases/latest/download/puppy-dalgona.zip"><img src="docs/download-en.svg" alt="Download for Mac" height="64"></a><br>
  Free · macOS 13 or later · Apple Silicon and Intel · <a href="#install">How to install</a>
</p>

![Dalgona dives into a pile of snow and pops out with snow on its head](docs/dive.gif)

Dalgona is a golden retriever who lives on your Mac's screen. Snow falls, piles up on your windows and along the bottom of the screen, and Dalgona plays in it.

The snow stops while you work and starts again when you take a break. Free and open source.

| Rub for a belly flop | Throw the frisbee |
|---|---|
| ![Rub for a belly flop](docs/belly.gif) | ![Throw the frisbee](docs/frisbee.gif) |
| **Throw snowballs** | **Shake the snow off the tree** |
| ![Throw snowballs](docs/snowman.gif) | ![Shake the snow off the tree](docs/tree.gif) |

## Download

**[Download puppy-dalgona.zip](https://github.com/wj2kim/puppy-dalgona/releases/latest/download/puppy-dalgona.zip)**

Requires macOS 13 or later. Works on Apple Silicon and Intel.

Use the link above. GitHub's green **Code → Download ZIP** button gives you the source code, not the app.

## Install

1. Unzip it and move `Puppy Dalgona.app` to your **Applications** folder.
2. Double-click the app. macOS shows a **"Puppy Dalgona" Not Opened** warning.
3. Click **Done**. The blue **Move to Trash** button deletes the app.
4. Open **System Settings → Privacy & Security**, scroll down to **Security**, and click **Open Anyway**.
5. Click **Open Anyway** again when asked, then confirm with your Mac password or Touch ID.

You only do this once. You don't need any Terminal command that turns off security features (`xattr`, `spctl`).

**Why the warning?** This is a free app that hasn't been notarized through Apple's paid developer program, so Apple can't vouch for it. It doesn't mean malware was found. All of the source code is in this repository.

**Clicked Move to Trash?** Take the app out of the Trash or download it again, then continue from step 2.

**Don't see Open Anyway?** Open the app once, click **Done** on the warning, then go back to System Settings. The button stays there for about an hour after you try to open the app.

## What it does

![Snow piled on a window falls off as the window moves](docs/window.gif)

- **Snow**: Falls after 30 seconds without mouse or keyboard input and stops when you get back to work. With multiple monitors, it only stops when you work on the one with the menu bar.
- **Snow that piles up**: On the bottom of the screen, the tops of your windows, and the tree. Move a window and its snow falls off.
- **Snowballs**: Drag up some snow from the ground and throw it. You can hit the snowman or the puppy. Click a knocked-down snowman to rebuild it.
- **Puppy**: Dalgona the golden retriever is the default. You can switch to a dachshund or a Shiba Inu from the menu.
  - Click for a happy puppy.
  - Hold and rub left and right for a belly flop.
  - Throw the frisbee and the puppy brings it back.
  - When the snow is deep, the puppy sometimes dives in. Double-click to make it dive right away.
- **Tree**: Click once to turn on the lights. Double-click to shake off the snow.

Use the puppy icon in the menu bar to set the amount of snow, show or hide the tree, snowman and puppy, and launch at login. The menu is in Korean or English, following your macOS language.

## Privacy

- It never connects to the internet.
- It doesn't read what you type or what's on your screen. It only looks at the time of your last input, the cursor position, and the position, size and owning app of each window.
- It doesn't ask for permissions such as Accessibility or Screen Recording.

## Uninstall

Choose **Quit** from the menu and delete `Puppy Dalgona.app` from your Applications folder.

## Build it yourself

```sh
scripts/build.sh        # build/Puppy Dalgona.app, build/puppy-dalgona.zip
```

You only need Xcode Command Line Tools. The art used by the app is in `Resources/`. The original sprite sheets aren't public, so `scripts/slice_art.py` is there for reference.

## License

The code is MIT. The art is All rights reserved: you may use it only to run the app and to build this repository as is. See [LICENSE](LICENSE).

The art was made with AI image generation tools and then touched up.
