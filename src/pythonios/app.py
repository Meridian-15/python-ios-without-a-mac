"""Minimal BeeWare Toga UI that renders clearly on iOS and desktop."""

import toga
from toga.constants import BOLD, CENTER, COLUMN
from toga.style import Pack

from pythonios.logic import format_counter, runtime_summary


class PythonIOSStarter(toga.App):
    def startup(self):
        self.tap_count = 0

        header = toga.Box(
            style=Pack(
                direction=COLUMN,
                background_color="#1D4ED8",
                margin=16,
                gap=6,
            )
        )
        header.add(
            toga.Label(
                "Python on iOS",
                style=Pack(
                    color="#FFFFFF",
                    font_size=24,
                    font_weight=BOLD,
                    text_align=CENTER,
                    margin_top=18,
                    margin_left=16,
                    margin_right=16,
                ),
            )
        )
        header.add(
            toga.Label(
                "Built with BeeWare Briefcase and Toga",
                style=Pack(
                    color="#DBEAFE",
                    font_size=13,
                    text_align=CENTER,
                    margin_bottom=18,
                    margin_left=16,
                    margin_right=16,
                ),
            )
        )

        card = toga.Box(
            style=Pack(
                direction=COLUMN,
                background_color="#FFFFFF",
                margin_left=16,
                margin_right=16,
                gap=12,
            )
        )
        card.add(
            toga.Label(
                runtime_summary(),
                style=Pack(
                    color="#0F172A",
                    font_size=15,
                    font_weight=BOLD,
                    text_align=CENTER,
                    margin_top=16,
                    margin_left=14,
                    margin_right=14,
                ),
            )
        )

        self.status_label = toga.Label(
            format_counter(self.tap_count),
            style=Pack(
                color="#334155",
                font_size=14,
                text_align=CENTER,
                margin_left=14,
                margin_right=14,
            ),
        )
        card.add(self.status_label)

        tap_button = toga.Button(
            "Tap to increment",
            on_press=self.on_tap,
            style=Pack(
                margin_top=4,
                margin_bottom=16,
                margin_left=20,
                margin_right=20,
            ),
        )
        card.add(tap_button)

        footer = toga.Label(
            "Edit src/pythonios/app.py on Windows or Linux,\nthen push to rebuild.",
            style=Pack(
                color="#475569",
                font_size=12,
                text_align=CENTER,
                margin=16,
            ),
        )

        main_box = toga.Box(
            children=[header, card, footer],
            style=Pack(
                direction=COLUMN,
                background_color="#F1F5F9",
                flex=1,
            ),
        )

        self.main_window = toga.MainWindow(title=self.formal_name)
        self.main_window.content = main_box
        self.main_window.show()

    def on_tap(self, widget):
        self.tap_count += 1
        self.status_label.text = format_counter(self.tap_count)


def main():
    return PythonIOSStarter()
