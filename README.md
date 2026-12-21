# flappy.vim

![flappy.vim gameplay](https://github.com/user-attachments/assets/4a12e6f2-6943-4701-bca9-57ed9d5b29af)

Flappy in Vim!

Requirements:
- Vim 9+ (needs `+timers`).

Run it with `:Flappy`.

By default, press `<Space>` / `<Up>` / `<CR>` / `k` to flap and `q` to quit. Every other letter, digit, punctuation and arrow key does nothing (including `:`), so there's no way to pause from inside the game.

## Options

Change the flap key (read each time `:Flappy` starts). Use a single key or a list; only the keys you set will flap:

```vim
let g:flap_key = 'k'                " just k
let g:flap_key = '<CR>'             " Enter
let g:flap_key = ['x', '<Up>']      " several
```

If `q` is a flap key, use `<Esc>` to quit.

Your best score is saved in `~/.vim/.flappy_best_score`. Delete the file to reset it.

