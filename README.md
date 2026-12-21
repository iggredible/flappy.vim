# flappy.vim

Minimal, endless flappy bird for Vim 9+ (vim9script, needs `+timers`).

Install: put this directory on your `runtimepath` (or use any plugin manager), then run `:Flappy`.

Keys: `<Space>` / `<Up>` / `<CR>` / `k` flap, `q` quit. Every other key is disabled (including `:`), so the game can't be paused.

## Options

Change the flap key (read each time `:Flappy` starts). Use a single key or a list; only the keys you set will flap:

```vim
let g:flap_key = 'k'                " just k
let g:flap_key = '<CR>'             " Enter
let g:flap_key = ['x', '<Up>']      " several
```

If `q` is a flap key, quit moves to `<Esc>`.

Your best score is saved in `~/.vim/.flappy_best_score` (written only on a new record: when you crash, quit, or exit Vim). Delete the file to reset it.

The field is at most 72x26, centred in the window. Bigger screens get margins, not a bigger (easier) game; smaller windows shrink it down to a minimum window of 40x15 (the terminal needs 2 more rows for the command line and tab line). Resizing while playing re-fits and re-centres it.

Speed slowly ramps up with score. Colours: `FlappyPipe`, `FlappyBird`, `FlappyGround`, `FlappySpark` highlight groups.
