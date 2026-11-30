{ pkgs, ... }:
{
  features.documents = true;

  home.packages = with pkgs; [
    (texlive.combine {
      inherit (texlive)
        scheme-small
        enumitem
        titlesec
        fancyhdr
        parskip
        booktabs
        tools
        collection-fontsrecommended
        hyperref
        xcolor
        ;
    })
    pandoc
  ];
}
