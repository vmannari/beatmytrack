"""Generate the redesigned Hovercraft source streams for pack.gd."""
from pathlib import Path
from mesh import Bank
from specials import hover


if __name__ == "__main__":
    output = Path(__file__).resolve().parents[2] / "build/competition-models"
    for quality in ["race", "full"]:
        bank = Bank(quality == "full")
        hover(bank)
        path = output / ("hovercraft_" + quality + ".bin")
        bank.write(path)
        print(path.name, flush=True)
