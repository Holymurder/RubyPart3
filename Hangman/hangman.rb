#!/usr/bin/env ruby
# encoding: UTF-8

require 'yaml'
require 'fileutils'
require 'open-uri'

# Налаштування
DICT_FILENAME = 'google-10000-english-no-swears.txt'
DICT_RAW_URL = 'https://raw.githubusercontent.com/first20hours/google-10000-english/master/google-10000-english-no-swears.txt'
SAVE_DIR = 'saves'
MIN_WORD_LEN = 5
MAX_WORD_LEN = 12
MAX_INCORRECT = 6 

FileUtils.mkdir_p(SAVE_DIR)

# Клас для збереження стану гри
class Hangman
  attr_accessor :secret, :correct_letters, :wrong_letters, :max_incorrect

  def initialize(secret, max_incorrect = MAX_INCORRECT)
    @secret = secret.downcase
    @correct_letters = Array.new(@secret.length, '_')
    @wrong_letters = []
    @max_incorrect = max_incorrect
  end

  def display_state
    puts "\nСлово: " + @correct_letters.join(' ')
    puts "Невірні літери: #{wrong_letters.empty? ? '-' : wrong_letters.join(', ')}"
    puts "Залишилося спроб: #{remaining_guesses}"
  end

  def remaining_guesses
    max_incorrect - @wrong_letters.length
  end

  def game_won?
    !@correct_letters.include?('_')
  end

  def game_lost?
    remaining_guesses <= 0
  end

  def already_guessed?(letter)
    @correct_letters.include?(letter) || @wrong_letters.include?(letter)
  end

  def guess_letter(letter)
    letter = letter.downcase
    return :already if already_guessed?(letter)

    if @secret.chars.include?(letter)
      @secret.chars.each_with_index do |ch, idx|
        @correct_letters[idx] = ch if ch == letter
      end
      :correct
    else
      @wrong_letters << letter
      :wrong
    end
  end

  def to_yaml
    YAML.dump({
      'secret' => @secret,
      'correct_letters' => @correct_letters,
      'wrong_letters' => @wrong_letters,
      'max_incorrect' => @max_incorrect
    })
  end

  def self.from_yaml_string(str)
    data = YAML.safe_load(str)
    obj = self.allocate
    obj.instance_variable_set(:@secret, data['secret'])
    obj.instance_variable_set(:@correct_letters, data['correct_letters'])
    obj.instance_variable_set(:@wrong_letters, data['wrong_letters'])
    obj.instance_variable_set(:@max_incorrect, data['max_incorrect'] || MAX_INCORRECT)
    obj
  end
end

# Завантаження словника (перше — локально, інакше — спробувати скачати)
def ensure_dictionary
  unless File.exist?(DICT_FILENAME)
    puts "Файл словника '#{DICT_FILENAME}' не знайдено."
    print "Спробувати завантажити словник з GitHub? (y/n): "
    if STDIN.gets&.chomp&.downcase == 'y'
      begin
        puts "Завантаження..."
        URI.open(DICT_RAW_URL) do |remote|
          File.open(DICT_FILENAME, 'wb') { |f| f.write(remote.read) }
        end
        puts "Словник збережено у #{DICT_FILENAME}."
      rescue => e
        puts "Не вдалося завантажити словник: #{e.message}"
        puts "Будь ласка, поклади файл #{DICT_FILENAME} поруч зі скриптом і запусти знову."
        exit
      end
    else
      puts "Без словника гра неможлива. Будь ласка, додай файл і запусти знову."
      exit
    end
  end
end

def load_dictionary
  ensure_dictionary
  words = []
  File.foreach(DICT_FILENAME) do |line|
    w = line.strip
    next if w.empty?
    # беремо лише слова, що складаються з літер a-z (в словнику англійські слова)
    if w =~ /\A[a-zA-Z]+\z/ && w.length.between?(MIN_WORD_LEN, MAX_WORD_LEN)
      words << w.downcase
    end
  end
  if words.empty?
    puts "У словнику не знайдено слів довжиною від #{MIN_WORD_LEN} до #{MAX_WORD_LEN}."
    exit
  end
  words
end

def choose_secret_word(words)
  words.sample
end

def list_saves
  saves = Dir.glob(File.join(SAVE_DIR, '*.yml')).sort
  if saves.empty?
    puts "Збережень немає."
    return []
  end
  puts "Доступні збереження:"
  saves.each_with_index do |path, idx|
    puts "#{idx + 1}) #{File.basename(path)} (#{File.size(path)} bytes)"
  end
  saves
end

def prompt_load_save
  saves = list_saves
  return nil if saves.empty?

  print "Введи номер збереження для завантаження (або натисни Enter, щоб почати нову гру): "
  input = STDIN.gets&.chomp
  return nil if input.nil? || input.strip.empty?

  idx = input.to_i
  if idx <= 0 || idx > saves.length
    puts "Невірний вибір."
    return nil
  end
  saves[idx - 1]
end

def save_game(game)
  timestamp = Time.now.strftime('%Y%m%d_%H%M%S')
  filename = File.join(SAVE_DIR, "hangman_#{timestamp}.yml")
  File.open(filename, 'w') { |f| f.write(game.to_yaml) }
  puts "Гру збережено у #{filename}."
end

# Головний цикл
def play
  words = load_dictionary

  puts "=== Hangman (Шибениця) ==="
  puts "1) Нова гра"
  puts "2) Завантажити збережену гру"
  print "Оберіть (1 або 2): "
  choice = STDIN.gets&.chomp

  game = nil
  if choice == '2'
    save_path = prompt_load_save
    if save_path
      begin
        yaml_str = File.read(save_path)
        game = Hangman.from_yaml_string(yaml_str)
        puts "Збереження завантажено: #{File.basename(save_path)}"
      rescue => e
        puts "Не вдалося завантажити збереження: #{e.message}"
        puts "Починаємо нову гру."
      end
    end
  end

  if game.nil?
    secret = choose_secret_word(words)
    game = Hangman.new(secret)
  end

  # цикл ходів
  loop do
    puts "\n-----------------------------"
    game.display_state

    # Перевірка кінця гри
    if game.game_won?
      puts "Вітаю! Ти вгадав слово: #{game.secret.upcase}"
      break
    elsif game.game_lost?
      puts "На жаль, ти програв. Секретне слово було: #{game.secret.upcase}"
      break
    end

    puts "На початку ходу ти можеш ввести:"
    puts " - букву (a..z) для вгадування"
    puts " - команду 'save' щоб зберегти гру зараз"
    print "Твій вибір: "
    input = STDIN.gets&.chomp
    if input.nil?
      puts "Вихід."
      break
    end
    input = input.strip

    if input.downcase == 'save'
      save_game(game)
      next
    end

    if input.length != 1 || input !~ /\A[a-zA-Z]\z/
      puts "Будь ласка, введи одну літеру (a..z) або 'save'."
      next
    end

    letter = input.downcase
    result = game.guess_letter(letter)
    case result
    when :already
      puts "Ти вже вводив цю літеру: '#{letter}'"
    when :correct
      puts "Чудово! Літера '#{letter}' є в слові."
    when :wrong
      puts "Нажаль, літери '#{letter}' немає в слові."
    end
  end

  puts "Дякую за гру!"
end

# Запуск
if __FILE__ == $0
  play
end
