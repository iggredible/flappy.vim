# flappy.vim

![flappy.vim gameplay](https://github.com/user-attachments/assets/4a12e6f2-6943-4701-bca9-57ed9d5b29af)

Flappy in Vim!

Requirements:
- Vim 9+ (needs `+timers`).

Run it with `:Flappy`.

Keys: `<Space>` / `<Up>` / `<CR>` / `k` flap, `q` quit. Every other key is disabled (including `:`), so the game can't be paused.

## Options

Change the flap key (read each time `:Flappy` starts). Use a single key or a list; only the keys you set will flap:

```vim
let g:flap_key = 'k'                " just k
let g:flap_key = '<CR>'             " Enter
let g:flap_key = ['x', '<Up>']      " several
```

If `q` is a flap key, use `<Esc>` to quit.

Your best score is saved in `~/.vim/.flappy_best_score`. Delete the file to reset it.

