{ config, ... }:
{
  modules.shared.sync.imports = [
    config.modules.shared.filen
    config.modules.shared.obsidian
  ];
}
