// App.cpp
#include "App.h"
#include "Solver.h"
#include <cstdlib>
#include <ctime>
#include <fstream>
#include <iostream>
#include <sstream>
using std::cout;
using std::string;

App::App() : loaded(false), smart(false) { library.addBuiltIn(); }

// Reads one line; exits cleanly if input ends
string App::ask(const string& prompt) const {
    cout << prompt;
    string s;
    if (!std::getline(std::cin, s)) std::exit(0);
    if (!s.empty() && s.back() == '\r') s.pop_back();
    return s;
}

// Repeats until a number in range is typed
int App::askInt(const string& prompt, int low, int high) const {
    while (true) {
        std::istringstream ss(ask(prompt));
        int n;
        char extra;
        if (ss >> n && !(ss >> extra) && n >= low && n <= high) return n;
        cout << "Invalid input. Enter a number from " << low << " to " << high << ".\n";
    }
}

// Validates a puzzle and makes it the current one
bool App::usePuzzle(const string& name, const string& cells) {
    Board temp;
    if (!temp.load(cells)) {
        cout << "Error: a puzzle needs exactly 81 digits (0-9).\n";
        return false;
    }
    if (!temp.isValid()) {
        view.draw(temp);
        cout << "Error: invalid puzzle, repeated digits are shown in red.\n";
        return false;
    }
    board = start = temp;
    puzzleName = name;
    loaded = true;
    replay.clear();
    view.draw(board);
    if (81 - board.emptyCount() < 17)
        cout << "Warning: fewer than 17 clues, so the solution cannot be unique.\n";
    cout << "Puzzle '" << name << "' is ready.\n";
    return true;
}

void App::enterPuzzle() {
    cout << "Type 9 rows of 9 digits (0 = empty).\n";
    string all;
    for (int r = 0; r < 9; r++) {
        string row = ask("Row " + std::to_string(r + 1) + ": ");
        if (row.size() != 9 || row.find_first_not_of("0123456789") != string::npos) {
            cout << "A row must be exactly 9 digits. Try this row again.\n";
            r--;
            continue;
        }
        all += row;
    }
    usePuzzle("Manual", all);
}

void App::loadFromFile() {
    string file = ask("File name: ");
    int n = library.loadFile(file);
    if (n < 0) cout << "Error: cannot open '" << file << "'.\n";
    else cout << n << " puzzle(s) added. Use option 3 to pick one.\n";
}

void App::pickPuzzle() {
    library.list();
    int i = askInt("Puzzle number: ", 1, library.size()) - 1;
    usePuzzle(library.get(i).name, library.get(i).cells);
}

// Solves, animates, reports and optionally saves
void App::solve() {
    if (!loaded) { cout << "Choose a puzzle first (option 1 or 3).\n"; return; }
    board = start;
    replay.clear();
    MoveQueue queue;
    Solver* solver;                              // polymorphism
    if (smart) solver = new SmartSolver(board, queue);
    else solver = new BacktrackingSolver(board, queue);

    std::clock_t t0 = std::clock();
    bool ok = solver->solve();
    double ms = 1000.0 * (std::clock() - t0) / CLOCKS_PER_SEC;

    Board shown = start;
    Move m;
    while (queue.dequeue(m)) {
        replay.addMove(m);
        if (m.type == PLACE) shown.setCell(m.row, m.col, m.digit);
        else shown.clearCell(m.row, m.col);
        if (view.getSpeed() != 4) {
            view.clearScreen();
            view.draw(shown, m.row, m.col);
            cout << (m.type == PLACE ? "Placed " : "Removed ") << m.digit << "\n";
            view.wait();
        }
    }
    view.draw(board);

    std::ostringstream report;
    report << "------------- SOLVING REPORT -------------\n"
           << "Puzzle name     : " << puzzleName << "\n"
           << "Solver used     : " << solver->name() << "\n"
           << "Empty cells     : " << start.emptyCount() << "\n"
           << "Digits placed   : " << solver->getPlaced() << "\n"
           << "Backtracks      : " << solver->getBacktracks() << "\n"
           << "Max stack depth : " << solver->getMaxDepth() << "\n"
           << "Time taken      : " << ms << " ms\n"
           << "Status          : " << (ok ? "SOLVED" : "NO SOLUTION") << "\n";
    cout << report.str();
    if (solver->truncated()) cout << "Note: replay keeps only the first 2,000,000 moves.\n";
    delete solver;

    if (ask("Save to results.txt? (y/n): ") == "y") {
        std::ofstream out("results.txt", std::ios::app);
        if (out << report.str() << "Grid: " << board.toString() << "\n\n") cout << "Saved.\n";
        else cout << "Error: could not write the file.\n";
    }
}

// Walks the linked list in both directions
void App::replayMoves() {
    if (replay.size() == 0) { cout << "Nothing to replay. Solve a puzzle first.\n"; return; }
    Board shown = start;
    replay.rewind();
    Move m;
    while (true) {
        cout << "Move " << replay.at() << " of " << replay.size() << "\n";
        string key = ask("n = next, p = previous, q = quit: ");
        if (key == "q") break;
        bool forward = key == "n";
        if (!forward && key != "p") { cout << "Unknown key.\n"; continue; }
        if (!(forward ? replay.stepForward(m) : replay.stepBack(m))) {
            cout << "No more moves in that direction.\n";
            continue;
        }
        if ((m.type == PLACE) == forward) shown.setCell(m.row, m.col, m.digit);
        else shown.clearCell(m.row, m.col);
        view.draw(shown, m.row, m.col);
    }
}

void App::libraryMenu() {
    cout << "1. List by difficulty\n2. Search by name\n";
    if (askInt("Choice: ", 1, 2) == 1) {
        library.sortByDifficulty();
        library.list();
        return;
    }
    string name = ask("Puzzle name: ");
    int i = library.search(name);
    if (i < 0) cout << "Not found.\n";
    else cout << "Found: " << name << " (" << library.get(i).empty << " empty cells)\n";
}

void App::queries() {
    cout << "1. Digits allowed in a cell\n2. List empty cells\n3. Last 5 moves\n";
    int q = askInt("Choice: ", 1, 3);
    if (q == 3) { replay.printLast(5); return; }
    if (!loaded) { cout << "Choose a puzzle first.\n"; return; }
    if (q == 2) {
        cout << start.emptyCount() << " empty cells (row,column):\n";
        for (int r = 0; r < 9; r++)
            for (int c = 0; c < 9; c++)
                if (start.get(r, c) == 0) cout << "(" << r + 1 << "," << c + 1 << ") ";
        cout << "\n";
        return;
    }
    int r = askInt("Row (1-9): ", 1, 9) - 1, c = askInt("Column (1-9): ", 1, 9) - 1;
    if (start.get(r, c) != 0) { cout << "Cell already holds " << start.get(r, c) << ".\n"; return; }
    cout << "Allowed digits: ";
    for (int d = 1; d <= 9; d++)
        if (start.isSafe(r, c, d)) cout << d << " ";
    cout << "\n";
}

void App::showHistory() const {
    std::ifstream in("results.txt");
    if (!in) { cout << "No saved history yet.\n"; return; }
    string line;
    while (std::getline(in, line)) cout << line << "\n";
}

void App::run() {
    while (true) {
        cout << "\n==========================================\n"
             << "     SUDOKU SOLVER VISUALIZER (C++)\n"
             << "==========================================\n"
             << "1. Enter a new puzzle\n2. Load puzzles from file\n3. Pick a puzzle\n"
             << "4. Choose solver   [" << (smart ? "Smart" : "Backtracking") << "]\n"
             << "5. Set speed       [" << view.speedName() << "]\n"
             << "6. Solve and visualize\n7. Replay last solution\n8. Puzzle library\n"
             << "9. Queries\n10. Saved history\n0. Exit\n";
        switch (askInt("Your choice: ", 0, 10)) {
            case 1: enterPuzzle(); break;
            case 2: loadFromFile(); break;
            case 3: pickPuzzle(); break;
            case 4: smart = askInt("1 = Backtracking, 2 = Smart: ", 1, 2) == 2; break;
            case 5: view.setSpeed(askInt("1 Slow, 2 Medium, 3 Fast, 4 Instant, 5 Step (Enter): ", 1, 5)); break;
            case 6: solve(); break;
            case 7: replayMoves(); break;
            case 8: libraryMenu(); break;
            case 9: queries(); break;
            case 10: showHistory(); break;
            case 0: cout << "Goodbye!\n"; return;
        }
    }
}
