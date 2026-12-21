" flappy.vim - a minimal, endless flappy bird. Run :Flappy
if exists('g:loaded_flappy') || v:version < 900 || !has('timers') || !has('reltime')
  finish
endif
let g:loaded_flappy = 1

" :nohlsearch must run here: Vim restores hlsearch state when a function returns.
command! -nargs=0 Flappy call flappy#Start() | nohlsearch
