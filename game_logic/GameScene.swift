//
//  GameScene.swift
//  reel_splash
//
//  Created by Alexey Meleshin on 11/11/25.
//

import SpriteKit
import SwiftUI

private enum Lane: String { case left, right, top }

enum FishColor: CaseIterable {
    case blue, red, yellow

    var imageName: String {
        switch self {
        case .blue: return "blue_fish"
        case .red: return "red_fish"
        case .yellow: return "yellow_fish"
        }
    }
}

struct PhysicsCategory {
    static let fish:  UInt32 = 1 << 0
    static let edge0: UInt32 = 1 << 1
    static let edge1: UInt32 = 1 << 2
    static let edge2: UInt32 = 1 << 3
}

final class FishNode: SKSpriteNode {
    let colorType: FishColor

    init(color: FishColor) {
        self.colorType = color
        let texture = SKTexture(imageNamed: color.imageName)
        super.init(texture: texture, color: .clear, size: texture.size())
        setScale(0.5)

        physicsBody = SKPhysicsBody(circleOfRadius: size.width / 2)
        physicsBody?.isDynamic = true
        physicsBody?.affectedByGravity = false
        physicsBody?.linearDamping = 0
        physicsBody?.collisionBitMask = 0
        physicsBody?.categoryBitMask = PhysicsCategory.fish
        physicsBody?.contactTestBitMask = PhysicsCategory.edge0 | PhysicsCategory.edge1 | PhysicsCategory.edge2
        physicsBody?.usesPreciseCollisionDetection = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - TriangleContainer (visible triangle + 3 edge bodies)
final class TriangleContainer: SKNode {

    private var edgeCentersLocal: [String: CGPoint] = [:]
    func edgeCenter(named name: String, in scene: SKScene) -> CGPoint? {
        guard let p = edgeCentersLocal[name] else { return nil }
        return self.convert(p, to: scene)
    }

    override init() {
        super.init()

        let sprite = SKSpriteNode(imageNamed: "triangle")
        // Поверка вокруг центра по X и на 2/3 по Y (0 внизу текстуры)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 2.0/3.0)
        sprite.setScale(0.6)
        addChild(sprite)

        let halfWidth = sprite.size.width / 2
        let W = sprite.size.width
        let H = sprite.size.height
        // При anchorPoint (0.5, 2/3) локальные координаты углов:
        // верх:   y =  (1 - 2/3) * H =  H/3
        // низ:    y = -2/3 * H       = -2H/3
        // лево/право: x = ±W/2
        let vertices = [
            CGPoint(x: 0,        y:  H/3),   // верхняя вершина
            CGPoint(x: -W/2,     y: -2*H/3), // нижняя левая
            CGPoint(x:  W/2,     y: -2*H/3)  // нижняя правая
        ]

        // Три невидимых ребра как edge-физтела — точный контакт по касанию линии
        var edgeMidpoints: [CGPoint] = []
        var edgeNodes: [SKNode] = []
        for i in 0..<3 {
            let v0 = vertices[i]
            let v1 = vertices[(i + 1) % 3]
            let edgeHolder = SKNode()
            edgeHolder.physicsBody = SKPhysicsBody(edgeFrom: v0, to: v1)
            edgeHolder.physicsBody?.isDynamic = false
            edgeHolder.physicsBody?.collisionBitMask = 0
            addChild(edgeHolder)
            edgeNodes.append(edgeHolder)
            edgeMidpoints.append(CGPoint(x: (v0.x + v1.x)/2, y: (v0.y + v1.y)/2))
        }
        // Определим правую/левую/«верхнюю» (смотрящую вверх) грань по положению середины ребра.
        // правая — с максимальным x, левая — с минимальным x,
        // «верхняя» грань — та, чья середина имеет МИНИМАЛЬНЫЙ y (нормаль смотрит вверх).
        guard let rightIndex = edgeMidpoints.enumerated().max(by: { $0.element.x < $1.element.x })?.offset,
              let leftIndex  = edgeMidpoints.enumerated().min(by: { $0.element.x < $1.element.x })?.offset,
              let topIndex   = edgeMidpoints.enumerated().min(by: { $0.element.y < $1.element.y })?.offset else { return }
        // Привязываем цвета к конкретным рёбрам треугольника:
        // верхняя грань — синяя, правая — красная, левая — жёлтая
        edgeNodes[topIndex].name   = "edge_blue"
        edgeNodes[rightIndex].name = "edge_red"
        edgeNodes[leftIndex].name  = "edge_yellow"

        edgeNodes[rightIndex].physicsBody?.categoryBitMask = PhysicsCategory.edge0
        edgeNodes[leftIndex].physicsBody?.categoryBitMask  = PhysicsCategory.edge1
        edgeNodes[topIndex].physicsBody?.categoryBitMask   = PhysicsCategory.edge2

        // Сохраним середины для доступа извне
        self.edgeCentersLocal = [
            "right": edgeMidpoints[rightIndex],
            "left":  edgeMidpoints[leftIndex],
            "top":   edgeMidpoints[topIndex]
        ]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

class GameScene: SKScene, SKPhysicsContactDelegate {
    private let triangle = TriangleContainer()
    private let rightButton = SKSpriteNode(imageNamed: "right_button")
    private let leftButton  = SKSpriteNode(imageNamed: "left_button")
    private var hearts: [SKSpriteNode] = []
    private var hp: Int = 3

    // Базовая раскладка цветов по направлениям при старте:
    // верхняя грань — синяя, правая — красная, левая — жёлтая
    private let initialLaneColor: [Lane: FishColor] = [
        .top:   .blue,
        .right: .red,
        .left:  .yellow
    ]
    // Текущая раскладка цветов (меняется при поворотах треугольника)
    private var laneColor: [Lane: FishColor] = [:]

    private var score: Int = 0
    private var bestScore: Int = 0
    private let scoreLabel = SKLabelNode(fontNamed: "JustAnotherHand-Regular")
    private let bestLabel  = SKLabelNode(fontNamed: "JustAnotherHand-Regular")

    // Колбэк для SwiftUI-экрана и флаг конца игры
    var onGameOver: ((Int, Int) -> Void)?
    private var isGameOver = false
    override func didMove(to view: SKView) {
        // Создаём узел с изображением фона
        let background = SKSpriteNode(imageNamed: "game_back")
        background.position = CGPoint(x: size.width / 2, y: size.height / 2)
        background.zPosition = -1 // чтобы фон был позади других элементов
        background.size = self.size // растягиваем на весь экран
        
        addChild(background)
        // Добавляем треугольник в центр
        triangle.position = CGPoint(x: size.width / 2, y: size.height / 2)
        addChild(triangle)
        // Кнопки управления (в правом нижнем углу)
        rightButton.name = "right_button"
        leftButton.name  = "left_button"

        rightButton.zPosition = 10
        leftButton.zPosition  = 10

        // Масштаб под размер экрана (чтобы не были огромными на маленьких девайсах)
        let baseScale: CGFloat = 0.9
        rightButton.setScale(baseScale)
        leftButton.setScale(baseScale)

        let margin: CGFloat = 20
        // Правую кнопку ставим в угол
        rightButton.position = CGPoint(
            x: size.width - margin - rightButton.size.width / 2,
            y: margin + rightButton.size.height / 2
        )
        // Левую — слева от правой с небольшим промежутком
        let spacing: CGFloat = 12
        leftButton.position = CGPoint(
            x: rightButton.position.x - rightButton.size.width - spacing,
            y: rightButton.position.y
        )

        addChild(rightButton)
        addChild(leftButton)
        
        // Hearts HUD (три сердца в углу, горизонтально)
        let marginTop: CGFloat = 20
        let marginLeft: CGFloat = 20
        let heartTex = SKTexture(imageNamed: "heart_on")
        let heartSize = heartTex.size()
        let spacingH: CGFloat = 8
        for i in 0..<3 {
            let h = SKSpriteNode(texture: heartTex)
            h.zPosition = 20
            let x = marginLeft + heartSize.width/2 + CGFloat(i) * (heartSize.width + spacingH)
            let y = size.height - marginTop - heartSize.height/2
            h.position = CGPoint(x: x, y: y)
            addChild(h)
            hearts.append(h)
        }
        updateHearts()

        // Score HUD (правый верхний угол)
        bestScore = UserDefaults.standard.integer(forKey: "bestScore")

        scoreLabel.text = "Score: 0"
        scoreLabel.fontSize = 28
        scoreLabel.fontColor = .white
        scoreLabel.horizontalAlignmentMode = .right
        scoreLabel.verticalAlignmentMode = .top
        scoreLabel.position = CGPoint(x: size.width - 20, y: size.height - 20)
        scoreLabel.zPosition = 20
        addChild(scoreLabel)

        bestLabel.text = "Best: \(bestScore)"
        bestLabel.fontSize = 16
        bestLabel.fontColor = .white
        bestLabel.horizontalAlignmentMode = .right
        bestLabel.verticalAlignmentMode = .top
        bestLabel.position = CGPoint(x: size.width - 20, y: scoreLabel.position.y - scoreLabel.fontSize - 6)
        bestLabel.zPosition = 20
        addChild(bestLabel)

        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self

        // Стартовый поворот и цвета граней по направлениям
        triangle.zRotation = 0
        laneColor = initialLaneColor

        startSpawning()
        // Стартовое состояние
        isGameOver = false
        hp = 3
        score = 0
        updateHearts()
        updateScoreLabels()
    }
    private func rotateClockwise() {
        let angle = 2 * CGFloat.pi / 3 // +120°
        let action = SKAction.rotate(byAngle: angle, duration: 0.12)
        triangle.run(action)

        // Обновляем раскладку цветов:
        // правая грань становится левой, левая — верхней, верхняя — правой
        let prev = laneColor.isEmpty ? initialLaneColor : laneColor
        laneColor[.left]  = prev[.right]
        laneColor[.top]   = prev[.left]
        laneColor[.right] = prev[.top]
    }

    private func rotateCounterClockwise() {
        let angle = -2 * CGFloat.pi / 3 // −120°
        let action = SKAction.rotate(byAngle: angle, duration: 0.12)
        triangle.run(action)

        // Обновляем раскладку цветов:
        // правая грань становится верхней, верхняя — левой, левая — правой
        let prev = laneColor.isEmpty ? initialLaneColor : laneColor
        laneColor[.top]   = prev[.right]
        laneColor[.left]  = prev[.top]
        laneColor[.right] = prev[.left]
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isGameOver { return }
        guard let touch = touches.first else { return }
        let location = touch.location(in: self)
        let tappedNodes = nodes(at: location)
        // Проверяем по имени, чтобы не зависеть от порядка массива
        if tappedNodes.contains(where: { $0.name == rightButton.name }) {
            rotateClockwise()
            return
        }
        if tappedNodes.contains(where: { $0.name == leftButton.name }) {
            rotateCounterClockwise()
            return
        }
    }
    
    private func startSpawning() {
        // Первичный запуск последовательно: верхняя → правая → левая
        // Далее каждый лейн сам себя респавнит в finishFish(_:lane:)
        let delay: TimeInterval = 3.0 // увеличили паузу между спавнами рыбок
        run(.sequence([
            .run { [weak self] in self?.spawnTopFish() },
            .wait(forDuration: delay),
            .run { [weak self] in self?.spawnRightFish() },
            .wait(forDuration: delay),
            .run { [weak self] in self?.spawnLeftFish() }
        ]))
    }

    private func spawnLeftFish() {
        guard let leftMid = triangle.edgeCenter(named: "left", in: self) else { return }
        let angle: CGFloat = .pi / 6  // 30° к оси X
        let dir = CGVector(dx: cos(angle), dy: sin(angle))
        let L = max(size.width, size.height) / 2 + 80 // чуть за пределами экрана
        let start = CGPoint(x: leftMid.x - dir.dx * L, y: leftMid.y - dir.dy * L)
        let center = CGPoint(x: size.width/2, y: size.height/2)
        spawnFish(from: start, to: center, lane: .left)
    }

    private func spawnRightFish() {
        guard let rightMid = triangle.edgeCenter(named: "right", in: self) else { return }
        let angle: CGFloat = 5 * .pi / 6  // 150° к оси X
        let dir = CGVector(dx: cos(angle), dy: sin(angle))
        let L = max(size.width, size.height) / 2 + 80 // чуть за пределами экрана
        let start = CGPoint(x: rightMid.x - dir.dx * L, y: rightMid.y - dir.dy * L)
        let center = CGPoint(x: size.width/2, y: size.height/2)
        spawnFish(from: start, to: center, lane: .right)
    }

    private func spawnTopFish() {
        let center = CGPoint(x: size.width/2, y: size.height/2)
        let startX = triangle.position.x
        let L = max(size.width, size.height) / 2 + 80 // такой же вылет за экран, как у боковых
        let start = CGPoint(x: startX, y: center.y + L)
        spawnFish(from: start, to: center, lane: .top)
    }

    private func spawnFish(from start: CGPoint, to target: CGPoint, lane: Lane) {
        let randomColor = FishColor.allCases.randomElement()!
        let fish = FishNode(color: randomColor)
        fish.name = "fish_\(lane.rawValue)"

        // Ориентация спрайта по требованиям:
        //  - верхняя: повернуть на 90° против часовой (CCW)
        //  - правая:  повернуть на 30° против часовой (CCW)
        //  - левая:   отразить по X и повернуть на 30° против часовой (CCW)
        switch lane {
        case .top:
            fish.zRotation = .pi / 2
        case .right:
            fish.zRotation = -.pi / 6 // 60° по часовой (или 300° против часовой)
        case .left:
            // зеркалим по X, сохраняя масштаб по модулю (у нас setScale(0.5))
            fish.xScale = -abs(fish.xScale)
            fish.zRotation = .pi / 6
        }

        fish.position = start
        addChild(fish)

        let distance = hypot(target.x - start.x, target.y - start.y)
        let speed: CGFloat = 80 // px/s (ещё более медленное движение)
        let duration = distance / speed
        let move = SKAction.move(to: target, duration: duration)
        let finish = SKAction.run { [weak self, weak fish] in
            guard let self, let fish = fish else { return }
            self.finishFish(fish, lane: lane)
        }
        fish.run(.sequence([move, finish]))
    }
    
    private func finishFish(_ fish: FishNode, lane: Lane) {
        fish.removeFromParent()

        // Если игра уже окончена — больше не спавним новых рыбок
        if isGameOver { return }

        switch lane {
        case .left:  spawnLeftFish()
        case .right: spawnRightFish()
        case .top:   spawnTopFish()
        }
    }
    
    private func updateHearts() {
        // Тушим справа налево: сначала правое, потом центральное, потом левое
        // hearts[0] — левое, hearts[1] — центр, hearts[2] — правое
        let onTex = SKTexture(imageNamed: "heart_on")
        let offTex = SKTexture(imageNamed: "heart_off")
        for (_, node) in hearts.enumerated() {
            node.texture = onTex
            node.size = onTex.size()
        }
        // Сколько потухших сердец = 3 - hp
        let offCount = max(0, min(3, 3 - hp))
        if offCount >= 1 { hearts[2].texture = offTex; hearts[2].size = offTex.size() }
        if offCount >= 2 { hearts[1].texture = offTex; hearts[1].size = offTex.size() }
        if offCount >= 3 { hearts[0].texture = offTex; hearts[0].size = offTex.size() }
    }

    private func updateScoreLabels() {
        scoreLabel.text = "Score: \(score)"
        bestLabel.text = "Best: \(bestScore)"
    }

    /// Сбрасывает состояние игры при нажатии Try Again:
    /// - обнуляет текущий счёт
    /// - восстанавливает жизни и сердечки
    /// - запускает новый цикл спавна рыбок
    func resetGame() {
        // Очищаем любые действия на сцене (включая schedule спавна)
        removeAllActions()
        
        // Удаляем всех оставшихся рыбок на сцене
        enumerateChildNodes(withName: "fish_*") { node, _ in
            node.removeFromParent()
        }
        
        // Сбрасываем состояние
        isGameOver = false
        hp = 3
        score = 0

        // Сброс поворота треугольника и цветов граней
        triangle.zRotation = 0
        laneColor = initialLaneColor
        
        updateHearts()
        updateScoreLabels()
        
        // Запускаем спавн рыбок заново
        startSpawning()
    }
    
    func didBegin(_ contact: SKPhysicsContact) {
        // Находим рыбку в контакте
        let fishNode: FishNode?
        if let fish = contact.bodyA.node as? FishNode {
            fishNode = fish
        } else if let fish = contact.bodyB.node as? FishNode {
            fishNode = fish
        } else {
            return
        }

        guard let fish = fishNode else { return }
        if isGameOver { return }

        // Обеспечиваем, что каждая рыбка обрабатывается только один раз
        if fish.userData == nil {
            fish.userData = NSMutableDictionary()
        }
        if let alreadyHandled = fish.userData?["handledCollision"] as? Bool, alreadyHandled {
            return
        }
        fish.userData?["handledCollision"] = true

        // Полностью отключаем физику этой рыбки
        fish.physicsBody?.categoryBitMask = 0
        fish.physicsBody?.contactTestBitMask = 0
        fish.physicsBody?.collisionBitMask = 0

        // Определяем, из какого направления приплыла рыбка (lane)
        let lane: Lane
        if fish.name == "fish_left" {
            lane = .left
        } else if fish.name == "fish_right" {
            lane = .right
        } else {
            lane = .top
        }

        // Цвет грани для этого направления по текущей раскладке
        let edgeClr = (laneColor.isEmpty ? initialLaneColor : laneColor)[lane] ?? .blue

        // 1) Если цвет рыбки совпадает с цветом грани — +5 очков, HP не меняем
        // 2) Если цвета разные — минус одно сердечко, очки не начисляем
        if edgeClr == fish.colorType {
            score += 5
            if score > bestScore {
                bestScore = score
                UserDefaults.standard.set(bestScore, forKey: "bestScore")
            }
            updateScoreLabels()
        } else {
            hp = max(0, hp - 1)
            updateHearts()

            if hp == 0 && !isGameOver {
                isGameOver = true
                onGameOver?(score, bestScore)
            }
        }

        // Рыбка после столкновения всегда исчезает с экрана
        fish.removeAllActions()
        fish.removeFromParent()

        // Если игра ещё не окончена — респавним новую рыбку в том же направлении
        guard !isGameOver else { return }

        switch lane {
        case .left:
            spawnLeftFish()
        case .right:
            spawnRightFish()
        case .top:
            spawnTopFish()
        }
    }
}
