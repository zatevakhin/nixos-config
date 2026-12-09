{...}: {
  flake.nixosModules.tmp = {...}: {
    # Wipe /tmp on every boot. It stays on disk rather than tmpfs: nix develop / nix-shell
    # TMPDIRs there can reach tens of GiB, too much for RAM on the small hosts.
    # Between reboots, systemd-tmpfiles still ages out files older than 10 days.
    boot.tmp.cleanOnBoot = true;
  };
}
