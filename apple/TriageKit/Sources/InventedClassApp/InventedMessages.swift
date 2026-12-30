#if DEBUG
    import Foundation

    extension InventedContent {
        static let office = Person(id: 301, name: "Secretaria Inventada", picture: "person-office.png")
        private static let teacher = Person(id: 302, name: "Prof. Clara Exemplo", picture: "person-teacher.png")
        private static let kitchen = Person(id: 303, name: "Cozinha Inventada")
        private static let library = Person(id: 304, name: "Biblioteca Inventada")
        private static let schoolOffice = Person(id: 311, name: "Invented School Office", picture: "person-office.png")
        private static let coach = Person(id: 312, name: "Coach Dan Example")

        /// The messages of a school in Portuguese and of one in English.
        public init(now: Date = .now) {
            func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

            let notices = Label(id: 401, title: "Comunicados", color: "f03e3e")
            let meals = Label(id: 402, title: "Alimentação", color: "2f9e44")
            let events = Label(id: 403, title: "Eventos", color: "fab005")
            let classroom = Label(id: 404, title: "Turma do 3º ano", color: "1c7ed6")
            let general = Label(id: 411, title: "School News", color: "7048e8")
            labels = [notices, meals, events, classroom, general]

            var all: [Message] = []
            func add(
                _ id: Int, _ inbox: Int, _ sender: Person, _ hours: Double, _ label: Label?, _ summary: String,
                _ body: String, _ change: (inout Message) -> Void = { _ in }
            ) {
                var message = Message(
                    id: id, inboxID: Self.inboxIDs[inbox], sender: sender, sent: ago(hours), summary: summary, body: body)
                message.label = label
                change(&message)
                all.append(message)
            }

            // MARK: The school in Portuguese

            add(
                1001, 0, Self.office, 0.4, notices, "Reunião de pais: confirme sua presença",
                """
                <p>Prezadas famílias,</p>
                <p>A <strong>reunião de pais</strong> do segundo semestre será no dia 14, às 19h, no auditório.</p>
                <p>Pauta:</p>
                <ul><li>Apresentação dos projetos do semestre</li><li>Calendário de avaliações</li>\
                <li>Conversa com os professores, com hora marcada:<ol><li>Língua Portuguesa</li><li>Matemática</li>\
                <li>Ciências</li></ol></li></ul>
                <p>Mais informações em <a href="https://www.example.com/reuniao">example.com/reuniao</a> ou pelo \
                e-mail secretaria@example.com.</p>
                <p>Atenciosamente,<br><em>Secretaria</em></p>
                """
            ) {
                $0.subject = "Reunião de pais do segundo semestre"
                $0.isUnread = true
                $0.groups = ["3º ano A", "3º ano B"]
                $0.recipients = 52
            }

            add(
                1002, 0, Self.teacher, 3, classroom, "Passeio ao parque: autorização e lista de materiais",
                """
                <p>Olá, famílias! Vejam o convite do nosso passeio:</p>
                <p><a href="https://www.example.com/passeio"><img src="{files}flyer.png" \
                alt="Convite do passeio ao parque"></a></p>
                <p>Cada criança precisa levar boné, garrafa de água e um lanche leve.</p>
                <p>A autorização está em anexo. Devolvam assinada até sexta-feira.</p>
                """
            ) {
                $0.subject = "Passeio ao parque"
                $0.isUnread = true
                $0.groups = ["3º ano A"]
                $0.recipients = 26
                $0.files = [
                    File(id: 501, type: "FILE", file: "authorization.pdf", name: "Autorização do passeio.pdf", size: 48_300),
                    File(id: 502, type: "IMAGE", file: "photo-park.jpg", name: "Parque.jpg", size: 212_000),
                    File(id: 503, type: "AUDIO", file: "greeting.wav", name: "Recado da turma.wav", size: 88_244),
                ]
            }

            add(
                1003, 0, Self.office, 7, events, "Enquete: qual dia é melhor para a feira de ciências?",
                "<p>Queridas famílias, ajudem a escolher o dia da feira de ciências.</p>"
            ) {
                $0.isUnread = true
                $0.polls = [
                    Poll(
                        id: 601, question: "Qual dia é melhor para a feira de ciências?",
                        options: [(6011, "Sábado de manhã"), (6012, "Sábado à tarde"), (6013, "Sexta-feira à noite")],
                        deadline: ago(-72))
                ]
            }

            add(
                1004, 0, Self.kitchen, 9, meals, "Cardápio da semana",
                ""
            ) {
                $0.isUnread = true
                $0.reports = [
                    Report(
                        id: 701, name: "Cardápio de segunda-feira",
                        rows: [
                            ("Lanche da manhã", ["Banana", "Iogurte natural"]),
                            ("Almoço", ["Arroz", "Feijão", "Frango assado", "Salada de tomate"]),
                            ("Lanche da tarde", ["Pão de queijo", "Suco de uva"]),
                        ]),
                    Report(
                        id: 702, name: "Cardápio de terça-feira",
                        rows: [
                            ("Lanche da manhã", ["Maçã"]),
                            ("Almoço", ["Macarrão com molho de tomate", "Brócolis"]),
                            ("Lanche da tarde", ["Bolo de cenoura", "Leite"]),
                        ]),
                ]
            }

            add(
                1005, 0, Self.teacher, 11, classroom, "Rotina do dia",
                "<p>Hoje a turma trabalhou com frações, ouviu uma história e brincou no pátio.</p>"
            ) {
                $0.isUnread = true
                $0.reports = [
                    Report(
                        id: 703, name: "Relatório diário",
                        rows: [("Alimentação", ["Comeu tudo"]), ("Sono", ["Não dormiu"]), ("Humor", ["Alegre"])])
                ]
            }

            add(
                1006, 0, Self.office, 26, notices, "Regulamento do uso do uniforme e dos espaços da escola",
                Self.longText
            ) {
                $0.subject = "Regulamento do uso do uniforme e dos espaços da escola"
                $0.recipients = 410
            }

            add(
                1007, 0, Self.library, 30, nil, "Livro emprestado: devolução até quinta",
                "O livro \"A Viagem Inventada\" deve ser devolvido até quinta-feira.\n\n"
                    + "Para renovar: https://www.example.com/biblioteca\n\nObrigada!")

            add(
                1008, 0, Self.office, 50, events, "Enquete: sabor do bolo da festa junina",
                "<p>Escolham até dois sabores.</p>"
            ) {
                $0.polls = [
                    Poll(
                        id: 602, question: "Quais sabores de bolo devemos servir?",
                        options: [(6021, "Milho"), (6022, "Fubá"), (6023, "Cenoura")], maxChoices: 2,
                        deadline: ago(-120), chosen: [6021])
                ]
            }

            add(
                1009, 0, Self.office, 74, events, "Enquete encerrada: tema da festa",
                "<p>Obrigado pelas respostas!</p>"
            ) {
                $0.polls = [
                    Poll(
                        id: 603, question: "Qual será o tema da festa?", options: [(6031, "Circo"), (6032, "Espaço")],
                        deadline: ago(24), isExpired: true, chosen: [6032]),
                    Poll(
                        id: 604, question: "Quem quer ajudar na decoração?",
                        options: [(6041, "Posso ajudar"), (6042, "Não posso")], isDeleted: true),
                ]
            }

            add(
                1010, 0, Self.office, 80, notices, "Ficha de saúde e taxa de material",
                "<p>Preencham a ficha de saúde e vejam a cobrança da taxa de material.</p>"
                    + "<iframe src=\"https://www.example.com/video\"></iframe>"
            ) {
                $0.forms = 1
                $0.charges = 1
                $0.events = 1
            }

            add(
                1011, 0, Person(id: Self.inboxIDs[0], name: "Bia Exemplo"), 96, nil, "Falta na sexta-feira",
                "<p>A Bia não irá à escola na sexta-feira por causa de uma consulta.</p>"
            ) { $0.recipient = Self.office }

            add(
                1012, 0, Self.teacher, 100, classroom, "Vídeo da apresentação de música",
                "<p>O vídeo da apresentação está em anexo.</p>"
            ) { $0.files = [File(id: 504, type: "VIDEO", file: "clip.mp4", name: "Apresentação.mp4", size: 190_000)] }

            // Enough old messages to scroll, and to load in more than one page.
            for day in 0..<60 {
                add(
                    900 - day, 0, day.isMultiple(of: 3) ? Self.kitchen : Self.teacher, 124 + Double(day) * 24,
                    day.isMultiple(of: 3) ? meals : classroom,
                    day.isMultiple(of: 3) ? "Cardápio do dia" : "Rotina do dia: atividades e recados",
                    "<p>Mensagem inventada número \(day + 1).</p>")
            }

            // MARK: The school in English

            add(
                2001, 1, Self.schoolOffice, 1.5, general, "Early dismissal this Friday",
                """
                <h3>Early dismissal</h3>
                <p>This Friday, classes end at <b>12:30</b> because of a staff training.</p>
                <p>Please tell us who picks up your child:</p>
                <ol><li>Reply with the full name.</li><li>Bring a photo ID.</li></ol>
                <p>Questions? Call <a href="tel:+15555550100">+1 555 555 0100</a>.</p>
                """
            ) {
                $0.subject = "Early dismissal this Friday"
                $0.isUnread = true
                $0.groups = ["Grade 4"]
                $0.recipients = 48
            }

            add(
                2002, 1, Self.coach, 28, general, "Soccer practice moves to the gym",
                "<p>Because of the rain, practice is in the gym today. Bring indoor shoes.</p>")

            add(
                2003, 1, Self.schoolOffice, 52, meals, "Lunch menu for next week", ""
            ) {
                $0.isUnread = true
                $0.reports = [
                    Report(
                        id: 711, name: "Monday",
                        rows: [("Main dish", ["Vegetable soup"]), ("Side", ["Bread", "Green salad"]), ("Dessert", ["Pear"])])
                ]
            }

            add(
                2004, 1, Self.schoolOffice, 90, nil, "Library week photos",
                "<p>Thank you for joining library week!</p>"
            ) {
                $0.files = [
                    File(id: 511, type: "IMAGE", file: "photo-library.jpg", name: "Library week.jpg", size: 240_000)
                ]
            }

            messages = all.sorted { $0.sent > $1.sent }

            moments = [
                Moment(
                    id: 3001, inboxID: Self.inboxIDs[0], author: Self.teacher, created: ago(5),
                    caption: "<p>Manhã de pintura no jardim. #arte</p>",
                    files: ["photo-garden.jpg", "photo-park.jpg", "photo-library.jpg"], likes: 12),
                Moment(
                    id: 3002, inboxID: Self.inboxIDs[0], author: Self.office, created: ago(30),
                    caption: "<p>Ensaio da apresentação de música.</p>", files: ["clip.mp4"], isLiked: true, likes: 31),
                Moment(
                    id: 3003, inboxID: Self.inboxIDs[0], author: Self.library, created: ago(80), caption: "",
                    files: ["photo-library.jpg"]),
                Moment(
                    id: 3101, inboxID: Self.inboxIDs[1], author: Self.schoolOffice, created: ago(20),
                    caption: "<p>Our new garden is open!</p>", files: ["photo-garden.jpg", "clip.mp4"], likes: 1),
            ]
            // Enough old moments to load in more than one page.
            let photos = ["photo-garden.jpg", "photo-park.jpg", "photo-library.jpg"]
            for day in 0..<45 {
                moments.append(
                    Moment(
                        id: 2999 - day, inboxID: Self.inboxIDs[0], author: day.isMultiple(of: 2) ? Self.teacher : Self.office,
                        created: ago(104 + Double(day) * 24), caption: "<p>Momento inventado número \(day + 1).</p>",
                        files: [photos[day % photos.count]], likes: day % 5))
            }
        }

        private static let longText: String = {
            let sections = [
                (
                    "Uniforme",
                    "O uniforme é usado todos os dias, também nos passeios. As peças têm o nome da criança em uma "
                        + "etiqueta costurada. Nos dias frios, qualquer casaco pode ser usado por cima do uniforme."
                ),
                (
                    "Entrada e saída",
                    "O portão abre às 7h10 e fecha às 7h35. Depois desse horário, a entrada é feita pela secretaria. "
                        + "Na saída, a criança só vai embora com as pessoas que constam na ficha de autorização."
                ),
                (
                    "Biblioteca",
                    "Cada criança pode levar dois livros por semana. O prazo de devolução é de sete dias e pode ser "
                        + "renovado uma vez. Livros perdidos são repostos por outro exemplar do mesmo título."
                ),
                (
                    "Quadra e pátio",
                    "A quadra é usada com tênis de sola clara. Bolas trazidas de casa ficam guardadas na sala do "
                        + "professor de Educação Física até o fim do dia."
                ),
                (
                    "Alimentação",
                    "O cardápio é enviado toda semana. Alergias e restrições devem ser informadas por escrito, com a "
                        + "orientação médica, para que a cozinha prepare um prato separado."
                ),
                (
                    "Objetos perdidos",
                    "O que é encontrado fica na recepção durante trinta dias. Depois desse prazo, as peças em bom "
                        + "estado são doadas."
                ),
            ]
            let body = sections.enumerated().map { index, section in
                "<h3>\(index + 1). \(section.0)</h3><p>\(section.1)</p><p>\(section.1)</p>"
            }.joined()
            return "<p>Prezadas famílias,</p><p>Este é o regulamento atualizado. "
                + "<u>Leiam com calma e guardem este texto.</u></p>\(body)"
                + "<blockquote><p>Dúvidas são respondidas pela secretaria, das 8h às 17h.</p></blockquote>"
        }()
    }
#endif
