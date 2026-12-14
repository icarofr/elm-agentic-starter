# The port is done: every gate script is Janet.
#
# The parity harness that compared each `.janet` port against its Python original
# was deleted with the originals — once they are gone there is nothing left to
# compare against, and a test that silently skips would be worse than none.
# What remains worth guarding is the port itself: a `.py` or `.sh` file added to
# `scripts/` later would reintroduce the second toolchain this port removed.
#
# Usage: janet scripts/janet/test/port-complete.janet

(var failures 0)

(defn walk-scripts [dir]
  (def out @[])
  (each name (os/dir dir)
    (def path (string dir "/" name))
    (if (= :directory (get (os/stat path) :mode))
      (array/concat out (walk-scripts path))
      (array/push out path)))
  out)

(def files (walk-scripts "scripts"))
(def legacy
  (filter |(or (string/has-suffix? ".py" $) (string/has-suffix? ".sh" $)) files))

(each path legacy
  (++ failures)
  (print (string "FAIL legacy script remains: " path)))

(when (= failures 0)
  (print (string "OK every script under scripts/ is Janet (" (length files) " file(s))")))

(os/exit (if (> failures 0) 1 0))
